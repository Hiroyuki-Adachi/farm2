class SchedulesController < ApplicationController
  include ReturnToIndex

  ScheduleTermOption = Struct.new(:term, :term_name, :start_date, :end_date, :disabled, keyword_init: true) do
    def disabled?
      disabled
    end
  end

  before_action :set_schedule, only: [:edit, :update, :destroy]
  before_action :set_masters, only: [:new, :create, :edit, :update]
  before_action :permit_only_self, only: [:edit, :update, :destroy]
  before_action :check_work_kind, only: [:create, :update]
  keeps_index_return_to path_method: :schedules_path

  def index
    @schedules = Schedule.for_organization(current_organization).usual
    @schedules = @schedules.by_worker(current_user.worker) unless current_user.admin?
    @schedules = ScheduleDecorator.decorate_collection(@schedules.page(params[:page] || 1))
  end

  def new
    @schedule = Schedule.new(
      worked_at: default_schedule_worked_at,
      work_type_id: @work_types.first&.id,
      term: 0,
      work_flag: true,
      farming_flag: true,
      line_flag: true,
      minutes_flag: true,
      calendar_remove_flag: false,
      organization_id: current_organization.id
    ).decorate
  end

  def edit; end

  def create
    @schedule = Schedule.new(schedule_params.merge(created_by: current_user.worker.id, organization_id: current_organization.id))
    Schedule.transaction do
      if @schedule.save
        @schedule.regist_sections(params[:section_ids])
        redirect_to @return_to
      else
        @schedule = @schedule.decorate
        render action: :new, status: :unprocessable_content
      end
    end
  end

  def update
    Schedule.transaction do
      if @schedule.update(schedule_params)
        @schedule.model.regist_sections(params[:section_ids])
        redirect_to @return_to
      else
        render action: :edit, status: :unprocessable_content
      end
    end
  end

  def destroy
    @schedule.destroy
    redirect_to @return_to, status: :see_other
  end

  def work_types
    @available_schedule_systems = available_schedule_systems
    @schedule_work_type_term = schedule_work_type_term(params[:term])
    @schedule_term_option = schedule_term_option(@schedule_work_type_term)
    @work_types = schedule_work_types(@schedule_work_type_term)
    @work_type_id = selected_work_type_id(@work_types, params[:work_type_id])
    @work_kinds = work_kinds_for(@work_type_id)

    render turbo_stream: [
      turbo_stream.replace(
        "schedule_work_types",
        partial: "schedules/work_types",
        locals: {
          work_types: @work_types,
          selected_work_type_id: @work_type_id
        }
      ),
      turbo_stream.update("work_kind_id") do
        helpers.options_from_collection_for_select(@work_kinds, :id, :name)
      end
    ]
  end

  private

  def set_schedule
    @schedule = Schedule.for_organization(current_organization).find(params[:id]).decorate
  end

  def schedule_params
    params.expect(
      schedule: [
        :worked_at,
        :work_type_id,
        :work_kind_id,
        :name,
        :work_flag,
        :start_at,
        :end_at,
        :calendar_remove_flag,
        :farming_flag,
        :line_flag,
        :minutes_flag
      ]
    )
      .merge(term: 0)
  end

  def set_masters
    @available_schedule_systems = available_schedule_systems
    @schedule_work_type_term = schedule_work_type_term(params[:schedule_work_type_term])
    @schedule_term_option = schedule_term_option(@schedule_work_type_term)
    @work_types = schedule_work_types(@schedule_work_type_term)
    @work_type_id = selected_work_type_id(@work_types, schedule_work_type_id)
    @work_kinds = work_kinds_for(@work_type_id)
    @sections = Section.for_organization(current_organization).usual_order
  end

  def available_schedule_systems
    systems = [current_system]
    systems << next_system

    schedule_system = current_organization.get_system(schedule_worked_at)
    systems << schedule_system if schedule_system

    systems.compact.uniq(&:term).sort_by(&:term).map do |system|
      ScheduleTermOption.new(
        term: system.term,
        term_name: system.term_name,
        start_date: system.start_date,
        end_date: system.end_date,
        disabled: false
      )
    end.tap do |options|
      next options if options.any? { |option| option.term == next_term }

      options << ScheduleTermOption.new(term: next_term, disabled: true)
      options.sort_by!(&:term)
    end
  end

  def schedule_work_type_term(term)
    term = term.presence&.to_i
    return term if @available_schedule_systems&.any? { |option| option.term == term && !option.disabled? }

    schedule_term = current_organization.get_term(schedule_worked_at)
    return schedule_term if @available_schedule_systems&.any? { |option| option.term == schedule_term && !option.disabled? }

    current_term
  end

  def schedule_work_type_id
    params.dig(:schedule, :work_type_id).presence || @schedule&.work_type_id
  end

  def schedule_term_option(term)
    @available_schedule_systems.find { |option| option.term == term }
  end

  def default_schedule_worked_at
    today = Time.zone.today
    return today if @schedule_term_option&.start_date && today.between?(@schedule_term_option.start_date, @schedule_term_option.end_date)

    @schedule_term_option&.start_date || today
  end

  def schedule_worked_at
    worked_at = params.dig(:schedule, :worked_at).presence
    if worked_at.present?
      begin
        return worked_at.to_date
      rescue ArgumentError, NoMethodError
      end
    end

    schedule = @schedule&.respond_to?(:model) ? @schedule.model : @schedule
    schedule&.worked_at
  end

  def schedule_work_types(term)
    WorkType.for_organization(current_organization).usual.by_term(term).includes(genre: :category)
  end

  def selected_work_type_id(work_types, work_type_id)
    work_type_id = work_type_id.presence&.to_i
    return work_type_id if work_types.any? { |work_type| work_type.id == work_type_id }

    work_types.first&.id
  end

  def schedule_term_label(option)
    return option.term_name if option.term_name.present?

    "翌年度"
  end
  helper_method :schedule_term_label

  def work_kinds_for(work_type_id)
    return [] if work_type_id.blank?

    organization_work_kinds.by_type(WorkType.for_organization(current_organization).find(work_type_id)) || []
  end

  def organization_work_kinds
    WorkKind.for_organization(current_organization)
  end

  # 他組織の作業種別は登録・更新させない(#1381)
  def check_work_kind
    work_kind_id = params.dig(:schedule, :work_kind_id)
    return if work_kind_id.blank? || organization_work_kinds.exists?(id: work_kind_id)

    to_error_path
  end

  def permit_only_self
    return true if current_user.admin?

    if (current_user.worker.id == @schedule.created_by) || @schedule.workers.any? { |w| w.id == current_user.worker.id }
      true
    else
      to_error_path
    end
  end
end
