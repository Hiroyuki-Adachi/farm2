class ChemicalTypesController < ApplicationController
  include PermitChecker
  include ReturnToIndex
  before_action :set_chemical_type, only: [:edit, :update, :destroy]
  before_action :set_work_kinds, only: [:new, :create, :edit, :update]
  keeps_index_return_to path_method: :chemical_types_path

  def index
    @chemical_types = ChemicalType.includes(:chemicals).order(:display_order)
    @chemical_types = ChemicalTypeDecorator.decorate_collection(@chemical_types)
  end

  def new
    @chemical_type = ChemicalType.new
  end

  def edit; end

  def create
    @chemical_type = ChemicalType.new(chemical_type_params)

    if @chemical_type.save
      update_work_kinds
      redirect_to chemical_types_path
    else
      render action: :new, status: :unprocessable_content
    end
  end

  def update
    if @chemical_type.update(chemical_type_params)
      update_work_kinds
      redirect_to @return_to
    else
      render action: :edit, status: :unprocessable_content
    end
  end

  def destroy
    @chemical_type.destroy
    redirect_to @return_to, status: :see_other
  end

  private

  def set_chemical_type
    @chemical_type = ChemicalType.includes(:work_kinds).find(params[:id])
  end

  def set_work_kinds
    @work_kinds = WorkKind.for_organization(current_organization).usual
  end

  def chemical_type_params
    params.expect(chemical_type: [:name, :display_order])
  end

  def update_work_kinds
    # 種別は組織共通のマスタのため、他組織の作業種別との関連は残す(#1380)
    organization_work_kinds = WorkKind.for_organization(current_organization)
    selected = params[:work_kinds] ? organization_work_kinds.find(params[:work_kinds]) : []
    @chemical_type.work_kinds = @chemical_type.work_kinds.where.not(organization_id: current_organization.id) + selected
  end
end
