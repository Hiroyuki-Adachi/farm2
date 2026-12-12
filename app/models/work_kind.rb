# == Schema Information
#
# Table name: work_kinds(作業種別マスタ)
#
#  id(作業種別マスタ)               :integer          not null, primary key
#  aggregation_flag(集計対象フラグ) :boolean          default(FALSE), not null
#  broccoli_mark(ブロッコリ記号)    :string(1)
#  deleted_at                       :datetime
#  display_order(表示順)            :integer          not null
#  land_flag(土地利用フラグ)        :boolean          default(TRUE), not null
#  name(作業種別名称)               :string(20)       not null
#  other_flag(その他フラグ)         :boolean          default(FALSE), not null
#  phonetic(作業種別ふりがな)       :string(40)       default(""), not null
#  created_at                       :datetime
#  updated_at                       :datetime
#  cost_type_id(原価種別)           :integer
#  organization_id(組織)            :bigint
#
# Indexes
#
#  index_work_kinds_on_deleted_at  (deleted_at)
#  work_kinds_2nd                  (organization_id,id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (organization_id => organizations.id)
#

class WorkKind < ApplicationRecord
  include Discard::Model

  self.discard_column = :deleted_at

  before_validation :clear_aggregation_flag_unless_landable
  after_save :save_price

  belongs_to :organization, optional: true
  belongs_to :cost_type

  has_many :machine_kinds, dependent: :destroy
  has_many :machine_types, -> { order("machine_types.display_order") }, through: :machine_kinds

  has_many :chemical_kinds, dependent: :destroy
  has_many :chemical_types, -> { order("chemical_types.display_order") }, through: :chemical_kinds

  has_many :work_kind_types, dependent: :destroy
  has_many :categories, through: :work_kind_types
  has_many :work_kind_prices, dependent: :destroy

  has_many :calendar_work_kinds, dependent: :destroy

  validates :name, presence: true
  validates :price, presence: true
  validates :phonetic, presence: true
  validates :phonetic, format: { with: /\A[\p{Hiragana}ー－A-Z0-9]+\z/ }, if: proc { |x| x.phonetic.present? }
  validates :display_order, presence: true

  validates :price, numericality: true, if: proc { |x| x.price.present? && @term.present? }
  validates :display_order, numericality: { only_integer: true }, if: proc { |x| x.display_order.present? }

  scope :for_organization, lambda { |organization|
    organization_id = organization.is_a?(Organization) ? organization.id : organization
    where(organization_id: organization_id)
  }
  scope :with_deleted, -> { with_discarded }
  scope :only_deleted, -> { with_discarded.discarded }

  scope :phonetic_order, -> { reorder(:phonetic, :display_order, :id) }
  scope :usual, -> { except_other.phonetic_order }
  scope :aggregatable, -> { kept.where(land_flag: true, aggregation_flag: true).phonetic_order }
  scope :landable, -> { kept.where(land_flag: true) }
  scope :by_type, lambda { |work_type|
    kept
      .joins(:work_kind_types)
      .where(work_kind_types: { work_category_id: work_type&.genre&.work_category_id })
      .order("work_kinds.other_flag, work_kinds.phonetic, work_kinds.display_order, work_kinds.id")
  }
  scope :except_other, -> { kept.where(other_flag: false) }
  scope :gaps, -> { kept.where.not(broccoli_mark: [nil, ""]).group(:broccoli_mark).order(:broccoli_mark).select("broccoli_mark, MAX(name) AS name") }

  attr_writer :price
  # 単価の表示・保存に使う年度と組織
  # 作業種別の所属組織とは別に持つ(#1273 Phase2までは他組織からも編集できるため)
  attr_accessor :term, :price_organization_id

  def term_price(term, organization_id:)
    @term_prices ||= {}
    @term_prices[[term, organization_id]] ||= WorkKindPrice.price(self, term, organization_id: organization_id)
  end

  def price
    term_price(@term, organization_id: price_organization_id)
  end

  def self.find_other
    find_by(other_flag: true)
  end

  private

  def clear_aggregation_flag_unless_landable
    self.aggregation_flag = false unless land_flag
  end

  def save_price
    work_kind_price = WorkKindPrice.find_by(work_kind_id: id, term: @term)
    if work_kind_price
      work_kind_price.update(price: @price)
    else
      WorkKindPrice.create(work_kind_id: id, term: @term, price: @price)
    end
    @term_prices&.delete_if { |(term, _organization_id), _price| term == @term }
  end
end
