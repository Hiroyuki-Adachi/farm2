class SystemsController < ApplicationController
  before_action :authorize_admin!, only: [:edit, :update]
  before_action :set_system
  helper FormTabsHelper

  def edit; end

  def update
    saved = current_organization.with_lock do
      @system.reload.update(system_params)
    end
    if saved
      redirect_to(menu_index_path)
    else
      render action: :edit, status: :unprocessable_content
    end
  end

  private

  def set_system
    @system = current_system
  end

  def system_params
    params.expect(system:
      [
        :start_date,
        :end_date,
        :term_name,
        :default_price,
        :default_fee,
        :dry_price,
        :adjust_price,
        :dry_adjust_price,
        :half_sum_flag,
        :waste_price,
        :relative_price,
        :waste_drying_price,
        :waste_adjust_price,
        :roll_price
      ])
  end
end
