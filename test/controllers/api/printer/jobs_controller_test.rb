require "test_helper"

class Api::Printer::JobsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @organization = organizations(:org)
    @token = @organization.issue_printer_token!
    @template = print_templates(:print_template_daily)
    @job = PrintJob.create!(organization: @organization, print_template: @template,
                            requested_by: users(:users1), copies: 3)
  end

  test "トークンがなければ401" do
    post claim_api_printer_jobs_path

    assert_response :unauthorized
    assert_predicate @job.reload, :status_waiting?
  end

  test "誤ったトークンや無効化したトークンは401" do
    post claim_api_printer_jobs_path, headers: auth("wrong-token")
    assert_response :unauthorized

    @organization.revoke_printer_token!
    post claim_api_printer_jobs_path, headers: auth(@token)
    assert_response :unauthorized
    assert_predicate @job.reload, :status_waiting?
  end

  test "印刷指示を確保し、部数と用紙の設定を返す" do
    post claim_api_printer_jobs_path, headers: auth(@token)

    assert_response :success
    body = response.parsed_body
    @job.reload
    assert_predicate @job, :status_claimed?
    assert_equal @job.id, body["id"]
    assert_equal @job.claim_token, body["claim_token"]
    assert_equal 3, body["copies"]
    assert_equal "iso_a5_148x210mm", body["media"]
    assert_equal "one-sided", body["sides"]
    assert_equal @template.title, body["title"]
  end

  test "待機中の印刷指示がなければ204" do
    @job.update!(status: :canceled)

    post claim_api_printer_jobs_path, headers: auth(@token)

    assert_response :no_content
  end

  test "他組織のトークンでは、この組織の印刷指示を確保・取得できない" do
    other_token = organizations(:org2).issue_printer_token!

    post claim_api_printer_jobs_path, headers: auth(other_token)
    assert_response :no_content
    assert_predicate @job.reload, :status_waiting?

    claim_token = claim
    get pdf_api_printer_job_path(@job), headers: auth(other_token, claim_token)
    assert_response :not_found
    post_result({ status: "submitted", cups_job_id: 1 }, claim_token, token: other_token)
    assert_response :not_found
    assert_predicate @job.reload, :status_claimed?
  end

  test "識別トークンを照合してPDFを返す" do
    claim_token = claim

    get pdf_api_printer_job_path(@job), headers: auth(@token, claim_token)

    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_equal @template.pdf_data.b, response.body.b
  end

  test "識別トークンが一致しなければPDFを返さない" do
    claim

    get pdf_api_printer_job_path(@job), headers: auth(@token, "x" * 64)
    assert_response :forbidden

    get pdf_api_printer_job_path(@job), headers: auth(@token)
    assert_response :forbidden
  end

  test "処理中でない印刷指示のPDFは返さない" do
    claim_token = claim
    @job.report_result!(status: "submitted", cups_job_id: 1)

    get pdf_api_printer_job_path(@job), headers: auth(@token, claim_token)

    assert_response :conflict
  end

  test "投入済の結果を記録し、同じ報告の二重送信も成功する" do
    claim_token = claim

    2.times do
      post_result({ status: "submitted", cups_job_id: 55 }, claim_token)
      assert_response :success
      assert_equal "submitted", response.parsed_body["status"]
    end

    assert_equal 55, @job.reload.cups_job_id
  end

  test "識別トークンはヘッダーだけで受け付け、パラメータでは受け付けない" do
    claim_token = claim

    get pdf_api_printer_job_path(@job, claim_token: claim_token), headers: auth(@token)
    assert_response :forbidden
    post_result({ status: "failed", error_message: "紙切れ", claim_token: claim_token }, nil)
    assert_response :forbidden
    assert_predicate @job.reload, :status_claimed?
  end

  test "識別トークンが一致しなければ結果を記録しない" do
    claim

    post_result({ status: "submitted", cups_job_id: 1 }, "x" * 64)

    assert_response :forbidden
    assert_predicate @job.reload, :status_claimed?
  end

  test "記録済みと異なる結果は409" do
    claim_token = claim
    post_result({ status: "submitted", cups_job_id: 1 }, claim_token)

    post_result({ status: "failed", error_message: "紙詰まり" }, claim_token)

    assert_response :conflict
    assert_predicate @job.reload, :status_submitted?
  end

  test "結果の内容が不正なら422" do
    claim_token = claim

    [
      { status: "waiting" },
      { status: "submitted" },
      { status: "submitted", cups_job_id: "abc" },
      { status: "failed" }
    ].each do |params|
      post_result(params, claim_token)
      assert_response :unprocessable_content, params.inspect
    end
    assert_predicate @job.reload, :status_claimed?
  end

  test "確保の前にタイムアウトした指示を要確認にする" do
    claim
    @job.update!(claimed_at: 11.minutes.ago)

    post claim_api_printer_jobs_path, headers: auth(@token)

    assert_response :no_content
    assert_predicate @job.reload, :status_unknown?
  end

  private

  def auth(token, claim_token = nil)
    headers = { "Authorization" => "Bearer #{token}" }
    headers["X-Claim-Token"] = claim_token if claim_token
    headers
  end

  def claim
    post claim_api_printer_jobs_path, headers: auth(@token)
    assert_response :success
    response.parsed_body["claim_token"]
  end

  def post_result(params, claim_token, token: @token)
    post result_api_printer_job_path(@job), params: params, headers: auth(token, claim_token)
  end
end
