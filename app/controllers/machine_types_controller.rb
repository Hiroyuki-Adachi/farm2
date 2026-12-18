class MachineTypesController < ApplicationController
  include PermitChecker
  include ReturnToIndex

  before_action :set_machine_type, only: [:edit, :update, :destroy]
  before_action :set_work_kinds, only: [:new, :create, :edit, :update]
  keeps_index_return_to path_method: :machine_types_path

  def index
    @machine_types = MachineType.includes(:machines).order(:display_order)
  end

  def new
    @machine_type = MachineType.new
  end

  def edit; end

  def create
    @machine_type = MachineType.new(machine_type_params)
    work_kinds = selected_work_kinds

    if @machine_type.save
      update_work_kinds(work_kinds)
      redirect_to machine_types_path
    else
      render action: :new, status: :unprocessable_content
    end
  end

  def update
    work_kinds = selected_work_kinds
    if @machine_type.update(machine_type_params)
      update_work_kinds(work_kinds)
      redirect_to @return_to
    else
      render action: :edit, status: :unprocessable_content
    end
  end

  def destroy
    @machine_type.destroy
    redirect_to @return_to, status: :see_other
  end

  private

  def set_machine_type
    @machine_type = MachineType.includes(:work_kinds).find(params[:id])
  end

  def set_work_kinds
    @work_kinds = WorkKind.for_organization(current_organization).usual
  end

  def machine_type_params
    params.expect(machine_type: [:name, :display_order, :code])
  end

  # 他組織の作業種別が含まれていれば、種別を保存する前に 404 にする(#1380)
  def selected_work_kinds
    params[:work_kinds] ? WorkKind.for_organization(current_organization).find(params[:work_kinds]) : []
  end

  # 種別は組織共通のマスタのため、他組織の作業種別との関連は残す(#1380)
  def update_work_kinds(selected)
    @machine_type.work_kinds = @machine_type.work_kinds.where.not(organization_id: current_organization.id) + selected
  end
end
