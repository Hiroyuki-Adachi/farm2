# == Schema Information
#
# Table name: dryings(乾燥)
#
#  id                       :bigint           not null, primary key
#  carried_on(搬入日)       :date             not null
#  copy_flag(複写フラグ)    :integer          default(0), not null
#  fixed_amount(確定額)     :decimal(7, )
#  shipped_on(出荷日)       :date
#  term(年度(期))           :integer          not null
#  water_content(水分)      :decimal(3, 1)
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  drying_type_id(乾燥種別) :integer          default("unset"), not null
#  home_id(担当世帯)        :integer          default(0), not null
#  work_type_id(作業分類)   :integer
#
# Indexes
#
#  dryings_secondary  (carried_on,home_id,copy_flag) UNIQUE
#

class Drying < ApplicationRecord
  include WorkTypeOrganizationValidation
  include SystemPeriodValidation

  KG_PER_BAG_RICE = 30
  KG_PER_BAG_WASTE = 25
  KG_PER_PACK_CONTAINER = 1080

  enum :drying_type_id, { unset: 0, country: 1, self: 2, another: 3, adjust: 4 }

  belongs_to :work_type, -> { with_deleted }
  belongs_to :home, -> { with_deleted }

  validates_work_type_organization organization: -> { home&.organization_id }, watch: [:home_id]
  validates_within_system_period :carried_on, organization: -> { home&.organization_id }, watch: [:home_id]
  has_many   :drying_moths, dependent: :destroy
  has_many   :drying_lands, dependent: :destroy
  has_one    :adjustment,   dependent: :destroy

  after_save :delete_child

  accepts_nested_attributes_for :drying_moths
  accepts_nested_attributes_for :drying_lands
  accepts_nested_attributes_for :adjustment

  validate :homes_belong_to_same_organization

  scope :for_organization, lambda { |organization|
    joins(:home).where(homes: { organization_id: organization.is_a?(Organization) ? organization.id : organization })
  }

  scope :by_home, lambda { |term, home|
    left_joins(:adjustment)
      .where(["dryings.term = ? AND (dryings.home_id = ? OR adjustments.home_id = ?)", term, home.id, home.id])
      .order(:carried_on).order(:id)
  }

  scope :for_harvest, lambda { |term, organization = nil|
    base = joins(:home, :work_type)
      .where(dryings: { term: term })
    base = base.merge(Home.for_organization(organization)) if organization
    base
      .order(Arel.sql("work_types.display_order, dryings.carried_on, homes.drying_order, dryings.id"))
  }

  def rice_bag
    (rice_weight || 0) / KG_PER_BAG_RICE
  end

  def rice_weight
    drying_moths.sum(:rice_weight)
  end

  def harvest_weight(system)
    return rice_weight || 0 if country?

    adjustment&.rice_weight(system) || 0
  end

  def waste_weight
    return 0 if country?

    adjustment&.waste_weight || 0
  end

  def waste_date
    return adjustment&.waste_date if adjustment&.waste_date.present?

    shipped_on
  end

  def adjust_only?(home_id)
    another? && adjustment&.home_id == home_id
  end

  def delete_child
    if country?
      adjustment&.destroy
    else
      drying_moths.destroy_all
    end
    self
  end

  def price(system, home_id)
    return system.adjust_price if adjust_only?(home_id)

    self? ? system.dry_adjust_price : system.dry_price
  end

  # 袋数(重さ/30)は搬入ごとに小数1位で切り捨てる(#1400)
  def harvest_bag(system)
    (harvest_weight(system).to_d / KG_PER_BAG_RICE).floor(1)
  end

  # 袋数に単価を掛ける。金額は丸めない。
  def amount(system, home_id)
    harvest_bag(system) * price(system, home_id)
  end

  def waste_price(sys, home_id)
    return sys.waste_adjust_price if adjust_only?(home_id)

    self? ? sys.waste_price : sys.waste_drying_price
  end

  def waste_amount(sys, home_id)
    waste_weight / KG_PER_BAG_WASTE * waste_price(sys, home_id)
  end

  def total_amount(system, home_id)
    amount(system, home_id) + waste_amount(system, home_id)
  end

  def self.calc_total(dryings, home, system)
    rice_totals = {
      adjust: 0.0,
      country: 0.0,
      self: 0.0
    }
    waste_totals = {
      adjust: 0.0,
      self: 0.0,
      another: 0.0
    }
    shipped_totals = {
      adjust: 0.0,
      country: 0.0,
      self: 0.0
    }
    # 金額は搬入ごとに切り捨てた袋数から求めるため、袋数も搬入ごとに切り捨ててから足す(#1400)
    bag_totals = {
      adjust: BigDecimal(0),
      country: BigDecimal(0),
      self: BigDecimal(0)
    }
    dryings.each do |drying|
      if drying.adjust_only?(home.id)
        rice_totals[:adjust] += drying.adjustment.rice_weight(system) || 0
        waste_totals[:adjust] += drying.adjustment.waste_weight || 0
        shipped_totals[:adjust] += drying.harvest_weight(system)
        bag_totals[:adjust] += drying.harvest_bag(system)
      elsif drying.another?
        rice_totals[:country] += drying.adjustment.rice_weight(system) || 0
        waste_totals[:another] += drying.waste_weight || 0
        shipped_totals[:country] += drying.harvest_weight(system)
        bag_totals[:country] += drying.harvest_bag(system)
      elsif drying.self?
        rice_totals[:self] += drying.adjustment.rice_weight(system) || 0
        waste_totals[:self] += drying.adjustment.waste_weight || 0
        shipped_totals[:self] += drying.harvest_weight(system)
        bag_totals[:self] += drying.harvest_bag(system)
      else
        rice_totals[:country] += drying.drying_moths.sum(:rice_weight) || 0
        waste_totals[:another] += drying.waste_weight || 0
        shipped_totals[:country] += drying.harvest_weight(system)
        bag_totals[:country] += drying.harvest_bag(system)
      end
    end
    [rice_totals, waste_totals, shipped_totals, bag_totals]
  end

  def copy
    Drying.create(
      carried_on: carried_on,
      term: term,
      home_id: home_id,
      copy_flag: Drying.where(carried_on: carried_on, home_id: home_id).maximum(:copy_flag) + 1
    )
  end

  def drying_type_name
    I18n.t("activerecord.enums.drying.drying_type_ids.#{drying_type_id}")
  end

  private

  def homes_belong_to_same_organization
    return if home.blank?
    return if adjustment.blank? || adjustment.home.blank? || adjustment.home.organization_id == home.organization_id

    errors.add(:base, "調整先の世帯は乾燥担当世帯と同じ組織にしてください。")
  end
end
