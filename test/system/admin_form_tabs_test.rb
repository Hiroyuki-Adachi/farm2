require "application_system_test_case"

class AdminFormTabsTest < ApplicationSystemTestCase
  setup do
    block_google_maps
    @user = users(:users1)
    @organization = organizations(:org)
    @system = systems(:s2015)
    login
  end

  test "管理情報はタブを切り替えて入力し、まとめて保存できる" do
    visit edit_organization_path(@organization)
    assert_selector "#organization-basic-tab.active"
    assert_no_selector "#organization_account_number", visible: true

    fill_in "organization_name", with: "タブ営農組合"
    click_button "全銀"
    assert_selector "#organization_account_number", visible: true
    assert_no_selector "#organization_name", visible: true
    fill_in "organization_account_number", with: "7654321"
    click_button "連携"
    fill_in "organization_url", with: "https://example.com/farm"
    click_button "登録"
    assert_selector "a", text: "作業日報管理"

    @organization.reload
    assert_equal "タブ営農組合", @organization.name
    assert_equal "7654321", @organization.account_number
    assert_equal "https://example.com/farm", @organization.url
  end

  test "管理情報で非表示のタブに入力エラーがあれば、そのタブを開いて送信を止める" do
    visit edit_organization_path(@organization)
    fill_in "organization_name", with: ""
    click_button "連携"
    assert_no_selector "#organization_name", visible: true

    click_button "登録"

    assert_selector "#organization-basic-tab.active"
    assert_selector "#organization_name", visible: true
    assert_current_path edit_organization_path(@organization)
    assert_not_equal "", @organization.reload.name
  end

  test "管理情報のサーバー側の入力エラーは、項目のタブに印を付けて開く" do
    visit edit_organization_path(@organization)
    click_button "全銀"
    # ブラウザの入力チェック(pattern)を外し、サーバー側のバリデーションを確認する
    page.execute_script("document.getElementById('organization_account_number').removeAttribute('pattern')")
    fill_in "organization_account_number", with: "123"
    click_button "基本"
    click_button "登録"

    assert_selector ".alert-danger"
    assert_selector "#organization-zengin-tab.active .badge", text: "!"
    assert_selector "#organization_account_number", visible: true
  end

  test "年度設定はタブを切り替えて入力し、まとめて保存できる" do
    visit edit_system_path(@system)
    assert_selector "#system-period-tab.active"

    fill_in "system_term_name", with: "タブ年度"
    click_button "単価"
    fill_in "system_dry_price", with: "1234"
    click_button "廃棄・ロール"
    fill_in "system_roll_price", with: "12.5"
    click_button "登録"
    assert_selector "a", text: "作業日報管理"

    @system.reload
    assert_equal "タブ年度", @system.term_name
    assert_equal 1234, @system.dry_price
    assert_equal BigDecimal("12.5"), @system.roll_price
  end

  test "年度設定で非表示のタブに入力エラーがあれば、そのタブを開いて送信を止める" do
    visit edit_system_path(@system)
    click_button "単価"
    fill_in "system_dry_price", with: ""
    click_button "廃棄・ロール"

    click_button "登録"

    assert_selector "#system-price-tab.active"
    assert_selector "#system_dry_price", visible: true
    assert_current_path edit_system_path(@system)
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
