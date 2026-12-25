require "test_helper"

class IpConfirmationCodeDeliverJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @user = users(:user_line_id_already_exists)
    @ip = IpList.start_confirmation!("5.5.5.5", @user)
  end

  # #1244 組織にLINEチャネルがあればそのチャネルから認証番号を送り、なければグローバル設定(nil)で送る
  test "組織のLINEチャネルから送る" do
    @user.organization.update!(line_channel_access_token: "org-token-1244")
    stub_line_friend

    assert_equal "org-token-1244", delivered_channel_token
  end

  test "組織のLINEチャネルが未設定ならグローバル設定で送る" do
    @user.organization.update!(line_channel_access_token: "")

    assert_nil delivered_channel_token
  end

  test "組織のLINEチャネルを友だち追加していなければグローバル設定で送る" do
    @user.organization.update!(line_channel_access_token: "org-token-1244")
    stub_line_friend(friend: false)

    assert_nil delivered_channel_token
  end

  test "同じ確認に対してジョブが2回動いても番号は1回だけ送る" do
    LineHookService.expects(:push_message).once

    2.times { IpConfirmationCodeDeliverJob.perform_now(@ip.id) }
  end

  test "IDが存在しない場合は何も送らない" do
    ip = IpList.start_confirmation!("6.6.6.6", nil)
    LineHookService.expects(:push_message).never

    assert_no_emails { IpConfirmationCodeDeliverJob.perform_now(ip.id) }
  end

  private

  def delivered_channel_token
    tokens = []
    LineHookService.stubs(:push_message).with { |*_args, **kwargs| tokens << kwargs[:channel_access_token] }
    IpConfirmationCodeDeliverJob.perform_now(@ip.id)

    assert_equal 1, tokens.size
    tokens.first
  end
end
