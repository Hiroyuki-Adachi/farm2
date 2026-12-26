# == Schema Information
#
# Table name: schedules(作業予定)
#
#  id(作業予定)                               :integer          not null, primary key
#  calendar_remove_flag(カレンダー削除フラグ) :boolean          default(FALSE), not null
#  created_by(作成者ID)                       :integer          default(0), not null
#  end_at(終了予定時刻)                       :time             default(2000-01-01 17:00:00.000000000 JST +09:00), not null
#  farming_flag(営農フラグ)                   :boolean          default(TRUE), not null
#  line_flag(LINEフラグ)                      :boolean          default(TRUE), not null
#  minutes_flag(議事録フラグ)                 :boolean          default(TRUE), not null
#  name(作業名称)                             :string(40)       not null
#  start_at(開始予定時刻)                     :time             default(2000-01-01 08:00:00.000000000 JST +09:00), not null
#  term(年度(期))                             :integer          not null
#  work_flag(作業フラグ)                      :boolean          default(TRUE), not null
#  worked_at(作業予定日)                      :date             not null
#  created_at                                 :datetime         not null
#  updated_at                                 :datetime         not null
#  organization_id(組織)                      :bigint           default(3), not null
#  work_kind_id(作業種別)                     :integer          default(0), not null
#  work_type_id(作業分類)                     :integer
#
# Indexes
#
#  index_schedules_on_organization_id                (organization_id)
#  index_schedules_on_organization_id_and_worked_at  (organization_id,worked_at)
#
# Foreign Keys
#
#  fk_rails_...  (organization_id => organizations.id)
#

class Schedule < ApplicationRecord
  include WorkTypeOrganizationValidation

  validates :worked_at, presence: true
  validates :name, length: { maximum: 40 }, if: proc { |x| x.name.present? }
  validate :validate_worked_at_system_period, if: :validate_worked_at_system_period?
  validate :validate_work_type_term, if: :validate_work_type_term?
  validate :validate_other_masters, if: :becoming_not_farming?

  DISPLAY_DAYS = 60

  belongs_to :work_type, -> { with_deleted }
  belongs_to :work_kind, -> { with_deleted }
  belongs_to :organization

  validates_work_type_organization organization: :organization_id

  has_many :schedule_workers, -> { order('schedule_workers.display_order') }, dependent: :destroy
  has_many :workers, -> { with_deleted }, through: :schedule_workers
  has_many :schedule_sections, dependent: :destroy
  has_many :sections, through: :schedule_sections

  has_one :minute, dependent: :destroy

  before_validation :set_organization
  before_save :for_farming_flag

  scope :for_organization, ->(organization) { where(organization_id: organization.is_a?(Organization) ? organization.id : organization) }

  scope :usual, lambda {
                  where(worked_at: (Time.zone.today - DISPLAY_DAYS.days)..)
                    .includes(:work_type, :work_kind, :sections, schedule_workers: [{ worker: :home }])
                    .order(worked_at: :ASC, id: :ASC)
                }

  scope :by_worker, ->(worker) { where([<<~SQL.squish, worker.id, worker.id]) }
    EXISTS (SELECT * FROM schedule_workers
          WHERE schedule_workers.schedule_id = schedules.id AND schedule_workers.worker_id = ?)
    OR schedules.created_by = ?
  SQL

  scope :for_delivery, ->(worker) { where([<<~SQL.squish, worker.id]) }
    EXISTS (SELECT * FROM schedule_workers
          WHERE schedule_workers.schedule_id = schedules.id AND schedule_workers.worker_id = ?)
  SQL

  scope :for_minute, lambda {
    where(["(worked_at BETWEEN (current_timestamp + '-1 year') AND current_timestamp) AND (minutes_flag = ?)", true])
      .order(worked_at: :ASC, id: :ASC)
  }

  scope :for_calendar, lambda { |term, work_kinds, organization|
    group(:worked_at, :work_kind_id)
      .select("min(schedules.id) AS id, schedules.worked_at, schedules.work_kind_id")
      .joins(sanitize_sql_array(["INNER JOIN systems ON systems.term = ? AND systems.organization_id = schedules.organization_id", term]))
      .includes(:work_kind, :minute)
      .where(work_kind_id: work_kinds, work_flag: false)
      .where(organization_id: organization.is_a?(Organization) ? organization.id : organization)
      .where("schedules.worked_at BETWEEN systems.start_date AND systems.end_date")
  }

  scope :for_training, lambda { |work|
    for_organization(work.organization_id)
      .where(worked_at: work.worked_at..)
      .where("work_flag = FALSE")
      .includes(:work_kind, :schedule_workers)
      .order(worked_at: :ASC, id: :ASC)
  }

  scope :linable, -> { where(line_flag: true) }
  scope :within_days_from_today, ->(days) { where(worked_at: Time.zone.today..(Time.zone.today + days.to_i.days)) }
  scope :by_section, lambda { |section_id|
    joins(:schedule_sections)
      .includes(:work_kind, schedule_workers: { worker: :home })
      .where(schedule_sections: { section_id: section_id })
      .where(worked_at: Time.zone.today..)
      .distinct
      .order(worked_at: :asc, id: :asc)
  }

  scope :tomorrow, -> { where(worked_at: Date.tomorrow) }
  scope :today, -> { where(worked_at: Time.zone.today) }
  scope :am_only, lambda {
    where("EXTRACT(HOUR FROM start_at) < 12")
  }
  scope :pm_only, lambda {
    where("EXTRACT(HOUR FROM start_at) >= 12")
  }

  def regist_workers(params)
    workers = []
    params.each do |param|
      worker_id = param[:worker_id].to_i
      workers << worker_id
      display_order = param[:display_order].to_i
      schedule_worker = schedule_workers.find_by(worker_id: worker_id)
      if schedule_worker
        # display_orderが異なる場合のみupdateを実行
        schedule_worker.update(display_order: display_order) if schedule_worker.display_order != display_order
      else
        ScheduleWorker.create(schedule_id: id, worker_id: worker_id, display_order: display_order)
      end
    end

    # このスケジュールに属さないworker_idを持つschedule_workersを削除
    schedule_workers.where.not(worker_id: workers).destroy_all
  end

  def regist_sections(section_ids)
    ActiveRecord::Base.transaction do
      section_ids = Section.for_organization(organization_id).where(id: Array(section_ids).map(&:to_i).uniq).pluck(:id)

      schedule_sections.where.not(section_id: section_ids).destroy_all

      exists_ids = schedule_sections.where(section_id: section_ids).pluck(:section_id)
      (section_ids - exists_ids).each do |section_id|
        ScheduleSection.create!(schedule_id: id, section_id: section_id)
      end
    end
  end

  private

  def set_organization
    # DBの初期値は作成者から補うが、明示的に指定した組織は保持する。
    return if organization_id.present? && (!new_record? || organization_id_came_from_user?)

    self.organization_id = Worker.with_deleted.find_by(id: created_by)&.organization_id if created_by.present?
    self.organization_id ||= Organization.order(:id).pick(:id)
  end

  def for_farming_flag
    if becoming_not_farming?
      self.work_kind_id = other_work_kind.id
      self.work_type_id = other_work_type.id
      self.minutes_flag = false
      self.work_flag = false
    end
  end

  def becoming_not_farming?
    farming_flag_changed? && !farming_flag
  end

  def other_work_kind
    WorkKind.for_organization(organization_id).find_other
  end

  def other_work_type
    WorkType.for_organization(organization_id).find_other
  end

  # 農作業以外の予定は「その他」の作業種別・作業分類にするため、未登録の組織では登録できない(#1381)
  def validate_other_masters
    errors.add(:base, "「その他」の作業種別が登録されていないため、農作業以外の予定は登録できません。") unless other_work_kind
    errors.add(:base, "「その他」の作業分類が登録されていないため、農作業以外の予定は登録できません。") unless other_work_type
  end

  def validate_worked_at_system_period?
    return true if new_record?

    will_save_change_to_worked_at? ||
      will_save_change_to_organization_id?
  end

  def validate_worked_at_system_period
    return if worked_at.blank? || organization_id.blank?
    return if schedule_system_for_worked_at

    errors.add(:worked_at, "に対応する年度がありません。")
  end

  def validate_work_type_term?
    return false unless farming_flag?
    return true if new_record?

    will_save_change_to_worked_at? ||
      will_save_change_to_work_type_id? ||
      will_save_change_to_organization_id? ||
      will_save_change_to_farming_flag?
  end

  def validate_work_type_term
    return if worked_at.blank? || organization_id.blank? || work_type_id.blank?

    system = schedule_system_for_worked_at
    return if system.blank?

    return if WorkType.for_organization(organization_id).usual.by_term(system.term).exists?(id: work_type_id)

    errors.add(:work_type_id, "は作業予定日の年度で使用できません。")
  end

  def schedule_system_for_worked_at
    System.get_system(worked_at, organization_id)
  end
end
