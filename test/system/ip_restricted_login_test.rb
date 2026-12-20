require "application_system_test_case"

class IpRestrictedLoginTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  teardown do
    page.driver.browser.headers.set({})
  end

  test "ホワイトリスト登録済みのIPはログイン画面にアクセスできる" do
    page.driver.browser.headers.set("X-Forwarded-For" => ip_lists(:ip_white).ip_address.to_s)

    visit root_path

    assert_selector '#login_name'
  end

  test "ブラックリスト登録済みのIPはログイン画面へのアクセスを拒否される" do
    page.driver.browser.headers.set("X-Forwarded-For" => ip_lists(:ip_black).ip_address.to_s)

    visit root_path

    assert_text "Service Temporarily Unavailable"
    assert_no_selector '#login_name'
  end

  test "未登録のIPは、届いた番号を入力するとログインできる" do
    page.driver.browser.headers.set("X-Forwarded-For" => "5.5.5.5")
    start_ip_confirmation(users(:users1).login_name)
    code = delivered_code

    submit_code(wrong_code(code))
    assert_text "ログインできませんでした。"

    submit_code(code)
    assert_current_path menu_index_path
  end

  test "番号を5回間違えるとロックされ、正しい番号でもログインできない" do
    page.driver.browser.headers.set("X-Forwarded-For" => "5.5.5.5")
    user = users(:users1)
    start_ip_confirmation(user.login_name)
    code = delivered_code

    User::MAX_FAILED_LOGIN_ATTEMPTS.times do |i|
      submit_code(wrong_code(code))
      assert_text "ログインできませんでした。"
      wait_until { user.reload.failed_login_attempts == i + 1 }
    end
    assert user.login_locked?

    submit_code(code)
    assert_text "ログインできませんでした。"
    assert_text "番号確認"
  end

  test "存在しないユーザIDでも番号入力へ進み、戻ることができる" do
    page.driver.browser.headers.set("X-Forwarded-For" => "5.5.5.5")
    start_ip_confirmation("unknown")

    click_link "ID入力に戻る"
    assert_text "ID確認"
  end

  private

  def start_ip_confirmation(login_name)
    visit root_path
    fill_in "ユーザID", with: login_name
    click_button "送信"
    assert_text "番号確認"
  end

  def delivered_code
    perform_enqueued_jobs(only: IpConfirmationCodeDeliverJob)
    ActionMailer::Base.deliveries.last.body.decoded[/^\d{6}$/]
  end

  def submit_code(code)
    fill_in "認証番号", with: code
    click_button "送信"
  end

  def wrong_code(code)
    code == "000000" ? "111111" : "000000"
  end

  # 直前の失敗のメッセージが残っていても、次の失敗が処理されるまで待つ
  def wait_until
    Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until yield }
  end
end
