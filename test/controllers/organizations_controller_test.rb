require 'test_helper'

class OrganizationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    login_as(users(:users1))
    @organization = Organization.first
  end

  test "管理マスタ変更画面表示" do
    get edit_organization_path(@organization)
    assert_response :success
  end

  test "管理マスタ変更(システム管理者以外)" do
    login_as(users(:user_manager))
    get edit_organization_path(@organization)
    assert_response :error
  end

  test "管理マスタ変更実行" do
    organization_name = "テスト営農組合"
    account_number = "2345678"
    assert_no_difference('Organization.count') do
      patch organization_path(@organization), params: { organization: { name: organization_name, account_number: account_number } }
    end
    assert_redirected_to menu_index_path

    @organization.reload
    assert_equal organization_name, @organization.name
    assert_equal account_number, @organization.account_number
  end

  test "LINEチャネル設定を登録できる" do
    patch organization_path(@organization), params: { organization: {
      line_channel_id: "1234567890", line_channel_access_token: "token", line_channel_secret: "secret"
    } }
    assert_redirected_to menu_index_path

    @organization.reload
    assert_equal "1234567890", @organization.line_channel_id
    assert_equal "token", @organization.line_channel_access_token
    assert_equal "secret", @organization.line_channel_secret
  end

  test "LINEのアクセストークン・シークレットは画面に表示せず空欄なら変更しない" do
    @organization.update!(line_channel_id: "1234567890", line_channel_access_token: "access-token-1242",
                          line_channel_secret: "channel-secret-1242")

    get edit_organization_path(@organization)
    assert_response :success
    assert_not_includes response.body, "access-token-1242"
    assert_not_includes response.body, "channel-secret-1242"
    assert_select "input#organization_line_channel_access_token:not([value])"
    assert_select "input#organization_line_channel_secret:not([value])"

    patch organization_path(@organization), params: { organization: {
      line_channel_id: "9876543210", line_channel_access_token: "", line_channel_secret: ""
    } }

    @organization.reload
    assert_equal "9876543210", @organization.line_channel_id
    assert_equal "access-token-1242", @organization.line_channel_access_token
    assert_equal "channel-secret-1242", @organization.line_channel_secret
  end

  test "LINEチャネル設定を削除できる" do
    @organization.update!(line_channel_id: "1234567890", line_channel_access_token: "token",
                          line_channel_secret: "secret")

    patch organization_path(@organization), params: {
      organization: { line_channel_id: "1234567890", line_channel_access_token: "", line_channel_secret: "" },
      clear_line_channel: "1"
    }

    @organization.reload
    assert_nil @organization.line_channel_id
    assert_nil @organization.line_channel_access_token
    assert_nil @organization.line_channel_secret
  end

  test "管理情報の画面はタブで表示し最初のタブを開く" do
    get edit_organization_path(@organization)

    assert_select "#organization-basic-tab.active", text: "基本"
    assert_select "#organization-zengin.tab-pane:not(.active) #organization_account_number"
    assert_select "#organization-work_defaults.tab-pane:not(.active) #organization_truck_id"
    assert_select "#organization-links.tab-pane:not(.active) #organization_line_channel_id"
    assert_select ".nav-tabs .badge", count: 0
  end

  test "管理情報の入力エラーは項目のタブに印を付けて開く" do
    patch organization_path(@organization), params: { organization: { account_number: "123" } }

    assert_response :unprocessable_content
    assert_select "#organization-zengin-tab.active .badge", text: "!"
    assert_select "#organization-zengin.tab-pane.active"
    assert_select "#organization-basic-tab:not(.active)"
    assert_select "#organization-basic-tab .badge", count: 0
  end

  test "印刷のタイムアウトを変更できる" do
    patch organization_path(@organization), params: { organization: { print_job_timeout_minutes: 30 } }

    assert_redirected_to menu_index_path
    assert_equal 30, @organization.reload.print_job_timeout_minutes
  end

  test "印刷のタイムアウトが範囲外なら連携タブに印を付ける" do
    patch organization_path(@organization), params: { organization: { print_job_timeout_minutes: 61 } }

    assert_response :unprocessable_content
    assert_select "#organization-links-tab.active .badge", text: "!"
    assert_select "#organization_print_job_timeout_minutes[value='61']"
    assert_equal 10, @organization.reload.print_job_timeout_minutes
  end

  test "印刷エージェントのトークンを発行し、次の画面で1回だけ表示する" do
    post issue_printer_token_organization_path(@organization)

    assert_redirected_to edit_organization_path(@organization, tab: "links")
    follow_redirect!
    token = css_select("#printer_token").first["value"]
    assert_equal @organization, Organization.authenticate_printer_token(token)
    assert_select "#flash_messages", text: /#{token}/, count: 0
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select "#organization-links-tab.active"
    assert_select "#printer_token_status", text: "発行済み"

    get edit_organization_path(@organization)
    assert_select "#printer_token", count: 0
    assert_not_includes response.headers["Cache-Control"].to_s, "no-store"
    assert_not_includes response.body, token
  end

  test "印刷エージェントのトークンを無効化する" do
    token = @organization.issue_printer_token!

    delete revoke_printer_token_organization_path(@organization)

    assert_redirected_to edit_organization_path(@organization, tab: "links")
    assert_nil Organization.authenticate_printer_token(token)
  end

  test "印刷エージェントのトークンはシステム管理者以外は発行・無効化できない" do
    token = @organization.issue_printer_token!
    login_as(users(:user_manager))

    post issue_printer_token_organization_path(@organization)
    delete revoke_printer_token_organization_path(@organization)

    assert_equal @organization, Organization.authenticate_printer_token(token)
  end
end
