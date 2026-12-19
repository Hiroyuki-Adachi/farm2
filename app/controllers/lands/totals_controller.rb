class Lands::TotalsController < ApplicationController
  include PermitChecker

  def index
    work_kinds = WorkKind.for_organization(current_organization)
    @work_kinds = work_kinds.landable.usual
    @work_kind_ids = []
    @work_kind_ids = params[:work_kinds].compact_blank if params[:work_kinds]
    # 他組織の作業種別は集計させない(#1381)
    @work_kind_names = work_kinds.find(@work_kind_ids).to_h { |work_kind| [work_kind.id, work_kind.name] }
    @lands = @work_kind_ids.present? ? LandTotalQuery.new(@work_kind_ids, current_system).call : []

    respond_to do |format|
      format.html
      format.csv do
        send_data render_to_string, filename: "land_totals_#{current_term}.csv", type: 'text/csv; charset=Windows-31J'
      end
    end
  end
end
