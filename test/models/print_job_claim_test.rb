require "test_helper"

# 印刷エージェントによる確保・タイムアウト・結果の報告(#1364)
class PrintJobClaimTest < ActiveSupport::TestCase
  setup do
    @organization = organizations(:org)
    @organization.update!(print_job_timeout_minutes: 10)
    @template = print_templates(:print_template_daily)
    @user = users(:users1)
  end

  test "待機中の印刷指示を古い順に確保し、識別トークンと確保日時を記録する" do
    first = create_job
    create_job

    claimed = PrintJob.claim_next!(@organization)

    assert_equal first, claimed
    assert_predicate claimed.reload, :status_claimed?
    assert_equal 64, claimed.claim_token.length
    assert_not_nil claimed.claimed_at
  end

  test "待機中の印刷指示がなければnilを返す" do
    assert_nil PrintJob.claim_next!(@organization)
  end

  test "他組織の印刷指示は確保しない" do
    other = PrintJob.create!(organization: organizations(:org2),
                             print_template: print_templates(:print_template_other_org),
                             requested_by: users(:user_admin_org2))

    assert_nil PrintJob.claim_next!(@organization)
    assert_predicate other.reload, :status_waiting?
  end

  test "確保からタイムアウトの分数が過ぎた処理中の指示は要確認にし、再実行しない" do
    expired = create_job(status: :claimed, claim_token: "a" * 64, claimed_at: 11.minutes.ago)
    recent = create_job(status: :claimed, claim_token: "b" * 64, claimed_at: 9.minutes.ago)

    assert_nil PrintJob.claim_next!(@organization)

    assert_predicate expired.reload, :status_unknown?
    assert_not_nil expired.finished_at
    assert_includes expired.error_message, "10分以内に印刷結果の報告がありませんでした"
    assert_predicate recent.reload, :status_claimed?
  end

  test "タイムアウトの分数は組織の設定に従う" do
    @organization.update!(print_job_timeout_minutes: 30)
    job = create_job(status: :claimed, claim_token: "a" * 64, claimed_at: 20.minutes.ago)

    PrintJob.transaction { PrintJob.expire_timed_out!(@organization) }

    assert_predicate job.reload, :status_claimed?
  end

  test "投入済の結果を記録する" do
    job = claimed_job

    assert_equal :ok, job.report_result!(status: "submitted", cups_job_id: 123)

    job.reload
    assert_predicate job, :status_submitted?
    assert_equal 123, job.cups_job_id
    assert_not_nil job.finished_at
  end

  test "失敗の結果をエラー内容とともに記録する" do
    job = claimed_job

    assert_equal :ok, job.report_result!(status: "failed", error_message: "あ" * 2000)

    job.reload
    assert_predicate job, :status_failed?
    assert_equal PrintJob::ERROR_MESSAGE_MAX, job.error_message.length
  end

  test "同じ結果の二重報告は記録済みとして成功し、内容を変えない" do
    job = claimed_job
    job.report_result!(status: "submitted", cups_job_id: 123)
    finished_at = job.reload.finished_at

    travel 1.minute do
      assert_equal :ok, job.report_result!(status: "submitted", cups_job_id: 123)
    end

    assert_equal finished_at, job.reload.finished_at
  end

  test "失敗の二重報告は、エラー内容が同じなら成功し、違えば競合として拒否する" do
    job = claimed_job
    job.report_result!(status: "failed", error_message: "あ" * 2000)

    assert_equal :ok, job.report_result!(status: "failed", error_message: "あ" * 2000)
    assert_equal :conflict, job.report_result!(status: "failed", error_message: "紙詰まり")
    assert_equal "あ" * (PrintJob::ERROR_MESSAGE_MAX - 3) + "...", job.reload.error_message
  end

  test "記録済みと異なる結果の報告は競合として拒否する" do
    job = claimed_job
    job.report_result!(status: "submitted", cups_job_id: 123)

    assert_equal :conflict, job.report_result!(status: "failed", error_message: "紙詰まり")
    assert_equal :conflict, job.report_result!(status: "submitted", cups_job_id: 999)
    assert_predicate job.reload, :status_submitted?
    assert_equal 123, job.cups_job_id
  end

  test "タイムアウトで要確認になった後に届いた結果は記録する" do
    job = create_job(status: :unknown, claim_token: "a" * 64, claimed_at: 20.minutes.ago, finished_at: 5.minutes.ago,
                     error_message: "10分以内に印刷結果の報告がありませんでした")

    assert_equal :ok, job.report_result!(status: "submitted", cups_job_id: 7)

    job.reload
    assert_predicate job, :status_submitted?
    assert_nil job.error_message
  end

  test "待機中・取消済の指示には結果を記録しない" do
    assert_equal :conflict, create_job.report_result!(status: "submitted", cups_job_id: 1)
    assert_equal :conflict, create_job(status: :canceled).report_result!(status: "submitted", cups_job_id: 1)
  end

  test "識別トークンを照合する" do
    job = claimed_job

    assert job.claim_token_matches?(job.claim_token)
    assert_not job.claim_token_matches?("x" * 64)
    assert_not job.claim_token_matches?(nil)
    assert_not create_job.claim_token_matches?(nil)
  end

  private

  def create_job(**attributes)
    PrintJob.create!(organization: @organization, print_template: @template, requested_by: @user, **attributes)
  end

  def claimed_job
    create_job
    PrintJob.claim_next!(@organization)
  end
end
