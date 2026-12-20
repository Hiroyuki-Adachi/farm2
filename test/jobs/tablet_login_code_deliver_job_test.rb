require "test_helper"

class TabletLoginCodeDeliverJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @user = users(:users1)
    @challenge = TabletLoginChallenge.create!(user: @user, ip_address: "9.9.9.9")
  end

  test "メールで届いた番号で認証できる" do
    LineHookService.expects(:push_message).never

    assert_emails(1) { TabletLoginCodeDeliverJob.perform_now(@challenge.id) }

    mail = ActionMailer::Base.deliveries.last
    assert_equal [@user.mail], mail.to
    assert_equal @user, @challenge.reload.authenticate!(mail.body.decoded[/^\d{6}$/])
  end

  test "LINEをメールより優先し、届いた番号で認証できる" do
    @user.update!(line_id: "U0987654321")
    message = nil
    LineHookService.expects(:push_message).once.with { |line_id, text, **| message = text if line_id == "U0987654321" }

    assert_no_emails { TabletLoginCodeDeliverJob.perform_now(@challenge.id) }

    assert_equal @user, @challenge.reload.authenticate!(message[/^\d{6}$/])
  end

  test "認証アプリが有効なら何も送らない" do
    @user.update!(otp_enabled: true, line_id: "U0987654321")
    LineHookService.expects(:push_message).never

    assert_no_emails { TabletLoginCodeDeliverJob.perform_now(@challenge.id) }
  end

  test "IDが存在しない場合は何も送らない" do
    challenge = TabletLoginChallenge.create!(user: nil, ip_address: "9.9.9.9")

    assert_no_emails { TabletLoginCodeDeliverJob.perform_now(challenge.id) }
  end
end
