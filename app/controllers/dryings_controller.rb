class DryingsController < ApplicationController
  include PermitManager

  before_action :set_drying, only: [:edit, :update, :destroy, :copy]
  before_action :set_homes, only: [:index, :edit]
  before_action :set_lands, only: [:edit]
  before_action :set_work_types, only: [:edit]
  before_action :build_drying, only: [:edit]

  def index
    @works = WorkDecorator.decorate_collection(Work.for_drying(current_term, current_organization))
    @new_drying = Drying.new(term: current_term)
    @dryings = Drying.for_organization(current_organization).where(term: current_term).to_a
  end

  def show
    @home = Home.for_organization(current_organization).find(params[:id])
    @dryings = DryingDecorator.decorate_collection(Drying.by_home(current_term, @home))
    @total_dryings, @waste_totals, _shipped_totals, @bag_totals = Drying.calc_total(@dryings, @home, current_system)
  end

  def edit
    @drying = @drying.decorate
  end

  def create
    @drying = Drying.new(drying_params)
    return to_error_path unless Home.for_organization(current_organization).exists?(id: @drying.home_id)

    validate_drying_lands!
    if @drying.save
      redirect_to dryings_path
    else
      # 一覧画面の描画に必要なデータがないため、一覧へ戻してエラーを表示する(#1351)
      redirect_to dryings_path, alert: @drying.errors.full_messages.join('、')
    end
  end

  def update
    validate_drying_lands!
    if @drying.update(drying_params)
      redirect_to drying_path(@drying.home)
    else
      # 編集画面の描画に必要な選択肢と子レコードを準備してから再表示する(#1351)
      prepare_edit
      render action: :edit, status: :unprocessable_content
    end
  end

  def destroy
    @drying.destroy
    redirect_to dryings_path, status: :see_other
  end

  def copy
    @drying.copy
    redirect_to drying_path(@drying.home)
  end

  private

  def drying_params
    params.require(:drying).permit(
      :term, :home_id, :work_type_id, :carried_on, :shipped_on, :water_content, :rice_weight,
      :drying_type_id,
      drying_moths_attributes: [
        :moth_count, :moth_no, :water_content, :moth_weight, :rice_weight, :id
      ],
      adjustment_attributes: [
        :home_id, :carried_on, :shipped_on, :id, :rice_bag, :half_weight, :waste_weight, :container_flag, :waste_date
      ],
      drying_lands_attributes: [
        :land_id, :display_order, :id
      ]
    )
  end

  def set_drying
    @drying = Drying.for_organization(current_organization).find(params[:id])
  end

  def default_moths
    moths = []
    DryingMoth::MAX_COUNT.times do |i|
      moths << { moth_count: (i + 1) }
    end
    moths
  end

  def default_lands
    lands = []
    DryingLand::MAX_COUNT.times do |i|
      lands << { display_order: i }
    end
    lands
  end

  def set_homes
    @homes = Home.for_organization(current_organization).for_drying.includes(:holder)
  end

  def set_lands
    @lands = WorkLand.by_worked_at(saved_carried_on, current_organization)
  end

  def set_work_types
    @work_types = Work.types_by_worked_at(saved_carried_on, current_organization)
  end

  # 更新に失敗したときは、送られた(期外の)搬入日ではなく保存済みの搬入日を基準に選択肢を用意する
  def saved_carried_on
    @drying.carried_on_in_database || @drying.carried_on
  end

  def prepare_edit
    set_homes
    set_lands
    set_work_types
    build_drying
    @drying = @drying.decorate
  end

  def build_drying
    @drying.drying_moths.build(default_moths) if @drying.drying_moths.empty?
    @drying.drying_lands.build(default_lands) if @drying.drying_lands.empty?
    @drying.build_adjustment unless @drying.adjustment
  end

  def validate_drying_lands!
    attributes = drying_params[:drying_lands_attributes]
    attributes = attributes.values if attributes.respond_to?(:values)
    ids = Array(attributes).filter_map { |values| values[:land_id].presence }
    Land.for_organization(current_organization).find(ids) if ids.present?
  end
end
