require "application_system_test_case"

# #1443 ニュース機能の有効・無効の切り替え
class OrganizationNewsTest < ApplicationSystemTestCase
  setup do
    block_google_maps
    @user = users(:users1)
    @organization = organizations(:org)
    user_topics(:user_topic1).update!(user: @user, pc_flag: true)
  end

  test "管理情報変更画面でニュース機能を無効・有効に切り替えられる" do
    login
    assert_selector "#topics_content", text: "ニュース"
    assert_selector "a", text: "検索ワード設定", visible: :all

    switch_news(from: true)
    assert_no_selector "#topics_content"
    assert_no_selector "a", text: "検索ワード設定", visible: :all
    assert_not @organization.reload.news_enabled

    switch_news(from: false)
    assert_selector "#topics_content", text: "ニュース"
    assert_selector "a", text: "検索ワード設定", visible: :all
    assert @organization.reload.news_enabled
  end

  private

  def switch_news(from:)
    visit edit_organization_path(@organization)
    click_button "連携"
    if from
      assert_checked_field "ニュース機能を使う"
      uncheck "ニュース機能を使う"
    else
      assert_unchecked_field "ニュース機能を使う"
      check "ニュース機能を使う"
    end
    click_button "登録"
    assert_selector "h1", text: @organization.name
  end

  def login
    visit root_path
    fill_in "login_name", with: @user.login_name
    fill_in "password", with: "password"
    click_button "認証する"
    assert_selector "a", text: "作業日報管理"
  end
end
