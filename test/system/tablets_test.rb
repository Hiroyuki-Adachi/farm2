require "application_system_test_case"

class TabletsTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  test "/tablets/ ログイン画面表示" do
    visit "/tablets/"

    assert_text "タブレットログイン"
    assert_button "QRコードを生成"
  end

  test "ユーザIDと認証番号でログインする" do
    visit "/tablets/"
    fill_in "ユーザID", with: users(:users1).login_name
    click_button "次へ"
    assert_text "認証番号の入力"

    perform_enqueued_jobs(only: TabletLoginCodeDeliverJob)
    code = ActionMailer::Base.deliveries.last.body.decoded[/^\d{6}$/]
    wrong_code = code == "000000" ? "111111" : "000000"

    fill_in "認証番号", with: wrong_code
    click_button "ログイン"
    assert_text "ログインできませんでした。"

    fill_in "認証番号", with: code
    click_button "ログイン"
    assert_current_path "/tablets/menu"
  end

  test "存在しないユーザIDでも番号入力へ進み、戻ることができる" do
    visit "/tablets/"
    fill_in "ユーザID", with: "unknown"
    click_button "次へ"
    assert_text "認証番号の入力"

    click_link "ID入力に戻る"
    assert_text "タブレットログイン"
  end
end
