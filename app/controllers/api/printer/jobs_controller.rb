# 印刷エージェントが印刷指示を確保し、PDFを取得し、結果を報告する
class Api::Printer::JobsController < Api::Printer::BaseController
  before_action :set_print_job, only: [:pdf, :result]
  before_action :verify_claim_token, only: [:pdf, :result]

  # POST /api/printer/jobs/claim
  def claim
    print_job = PrintJob.claim_next!(current_organization)
    return head :no_content unless print_job

    template = print_job.print_template
    render json: {
      id: print_job.id,
      claim_token: print_job.claim_token,
      copies: print_job.copies,
      media: template.cups_media,
      sides: template.cups_sides,
      title: template.title
    }
  end

  # GET /api/printer/jobs/:id/pdf
  def pdf
    return render_conflict unless @print_job.status_claimed?

    template = @print_job.print_template
    send_data template.pdf_data, type: "application/pdf", filename: template.pdf_filename
  end

  # POST /api/printer/jobs/:id/result
  def result
    attributes = result_params
    return render json: { error: "invalid_result" }, status: :unprocessable_content unless attributes

    if @print_job.report_result!(**attributes) == :ok
      render json: { id: @print_job.id, status: @print_job.status }
    else
      render_conflict
    end
  end

  private

  # 他組織の印刷指示は存在しないものとして扱う
  def set_print_job
    @print_job = PrintJob.for_organization(current_organization).find_by(id: params[:id])
    head :not_found unless @print_job
  end

  def verify_claim_token
    claim_token = request.headers["X-Claim-Token"].presence || params[:claim_token]
    return if @print_job.claim_token_matches?(claim_token)

    render json: { error: "invalid_claim_token" }, status: :forbidden
  end

  def render_conflict
    render json: { error: "conflict", status: @print_job.status }, status: :conflict
  end

  # 投入済(submitted)はCUPSのジョブ番号、失敗(failed)はエラー内容が必須
  def result_params
    status = params[:status].to_s
    return nil unless PrintJob::RESULT_STATUSES.include?(status)

    if status == "submitted"
      cups_job_id = Integer(params[:cups_job_id].to_s, exception: false)
      cups_job_id&.positive? ? { status: status, cups_job_id: cups_job_id } : nil
    else
      params[:error_message].present? ? { status: status, error_message: params[:error_message].to_s } : nil
    end
  end
end
