class CostTypesController < ApplicationController
  include PermitManager
  include ReturnToIndex
  before_action :set_cost_type, only: [:edit, :update, :destroy]
  before_action :set_work_kinds, only: [:new, :edit, :create, :update, :destroy]
  keeps_index_return_to path_method: :cost_types_path

  def index
    @cost_types = CostType.usual
  end

  def new
    @cost_type = CostType.new
  end

  def edit; end

  def create
    @cost_type = CostType.new(cost_type_params)
    if @cost_type.save
      redirect_to cost_types_path
    else
      render action: :new, status: :unprocessable_content
    end
  end

  def update
    if @cost_type.update(cost_type_params)
      redirect_to @return_to
    else
      render action: :edit, status: :unprocessable_content
    end
  end

  def destroy
    @cost_type.destroy
    redirect_to @return_to, status: :see_other
  end

  private

  def set_cost_type
    @cost_type = CostType.find(params[:id])
  end

  def set_work_kinds
    @work_kinds = organization_work_kinds.usual
  end

  def cost_type_params
    permitted = params.expect(cost_type: [:name, :phonetic, :display_order, { work_kind_ids: [] }])
    # チェックを全て外すと work_kind_ids は送信されない。CostType#save_work_kinds は保存のたびに
    # 全ての関連を外して work_kind_ids だけを付け直すため、未送信でも自組織の選択なしとして他組織の関連を渡す
    selected_ids = organization_work_kinds.find(Array(permitted[:work_kind_ids]).compact_blank).map(&:id)
    permitted.merge(work_kind_ids: other_organization_work_kind_ids + selected_ids)
  end

  def organization_work_kinds
    WorkKind.for_organization(current_organization)
  end

  # 原価種別は組織共通のマスタのため、他組織の作業種別との関連は残す(#1380)
  def other_organization_work_kind_ids
    return [] unless @cost_type&.persisted?

    @cost_type.work_kinds.where.not(organization_id: current_organization.id).ids
  end
end
