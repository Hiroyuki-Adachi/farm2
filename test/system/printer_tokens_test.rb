require "application_system_test_case"

# 管理情報の連携タブで、印刷エージェントのトークンを発行・再発行・無効化する(#1364)
class PrinterTokensTest < ApplicationSystemTestCase
  setup do
    block_google_maps
    # スムーズスクロール中にクリック位置がずれないようにする
    page.driver.browser.page.command("Emulation.setEmulatedMedia",
                                     features: [{ name: "prefers-reduced-motion", value: "reduce" }])
    @user = users(:users1)
    @organization = organizations(:org)
    login
  end

  test "トークンを発行すると1回だけ表示し、再発行・無効化できる" do
    visit edit_organization_path(@organization)
    click_button "連携"
    assert_selector "#printer_token_status", text: "未発行"

    click_button "発行"
    assert_selector "#organization-links-tab.active"
    token = find("#printer_token").value
    assert_equal @organization, Organization.authenticate_printer_token(token)
    assert_no_selector "#flash_messages", text: token
    assert_selector "#printer_token_status", text: "発行済み"

    visit edit_organization_path(@organization)
    click_button "連携"
    assert_no_selector "#printer_token"

    click_button "再発行"
    assert_selector "#popup_confirm_message", text: "今のトークンは使えなくなります"
    within("#popup_confirm") { click_button "はい" }
    new_token = find("#printer_token").value
    assert_not_equal token, new_token
    assert_nil Organization.authenticate_printer_token(token)

    click_button "無効化"
    assert_selector "#popup_confirm_message", text: "印刷エージェントから接続できなくなります"
    within("#popup_confirm") { click_button "はい" }
    assert_selector "#printer_token_status", text: "未発行"
    assert_nil Organization.authenticate_printer_token(new_token)
  end

  test "トークンの発行では管理情報の入力中の値を保存しない" do
    visit edit_organization_path(@organization)
    fill_in "organization_name", with: "保存しない名称"
    click_button "連携"

    click_button "発行"
    assert_selector "#printer_token"

    assert_not_equal "保存しない名称", @organization.reload.name
  end

  test "印刷のタイムアウトを連携タブで変更できる" do
    visit edit_organization_path(@organization)
    click_button "連携"
    fill_in "organization_print_job_timeout_minutes", with: "25"
    click_button "登録"
    assert_selector "a", text: "作業日報管理"

    assert_equal 25, @organization.reload.print_job_timeout_minutes
  end

  private

  def login
    visit root_path
    fill_in "login_name", with: @user.login_name
    fill_in "password", with: "password"
    click_button "認証する"
    assert_selector "a", text: "作業日報管理"
  end
end
