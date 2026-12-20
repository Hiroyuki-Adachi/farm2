require "test_helper"

class Tablets::IdLoginsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  HEADERS = { "REMOTE_ADDR" => "1.1.1.1" }.freeze

  setup do
    @user = users(:users1)
  end

  test "メールの番号でログインするとTB固定でメニューへ進む" do
    enter_id(" #{@user.login_name} ")
    enter_code(mailed_code)

    assert_redirected_to tablets_menu_index_path
    assert_equal @user.id, session[:user_id]
    assert_equal "TB", session[:access_target]
  end

  test "認証アプリの番号でログインできる" do
    @user.prepare_totp_secret!
    @user.enable_totp!

    enter_id(@user.login_name)
    enter_code(@user.totp.now)

    assert_redirected_to tablets_menu_index_path
    assert_equal @user.id, session[:user_id]
  end

  test "IDなし・認証手段なし・番号違い・ロック中・期限切れは同じ応答になる" do
    no_method = users(:user_manager)
    assert_not(no_method.otp_enabled || no_method.linable? || no_method.mailable?)

    bodies = ["unknown", no_method.login_name, @user.login_name].map { |login_name| failed_body(login_name) }

    @user.update!(locked_at: Time.current)
    bodies << failed_body(@user.login_name)
    @user.update!(locked_at: nil, failed_login_attempts: 0)

    enter_id(@user.login_name)
    travel 11.minutes do
      enter_code("000000")
      bodies << normalized_body
    end

    assert_equal 1, bodies.uniq.size
    assert_includes bodies.first, I18n.t("tablet_login.error")
  end

  test "IDが存在しなくてもIPをブロックしない" do
    assert_no_difference "IpList.count" do
      enter_id("unknown")
    end
  end

  test "1分以内に同じIDを入れ直しても送信済みの番号を使える" do
    enter_id(@user.login_name)
    code = mailed_code

    assert_no_difference "TabletLoginChallenge.count" do
      enter_id(@user.login_name)
    end
    enter_code(code)

    assert_redirected_to tablets_menu_index_path
  end

  test "送信が遅れても、送信から1分以内の入れ直しでは届いた番号を使える" do
    freeze_time
    enter_id(@user.login_name)
    travel 30.seconds
    code = mailed_code

    travel 31.seconds
    enter_id(@user.login_name)
    assert_no_emails { perform_enqueued_jobs(only: TabletLoginCodeDeliverJob) }
    enter_code(code)

    assert_redirected_to tablets_menu_index_path
  end

  test "送信前に入れ直した場合は、最後の入力に対する番号だけが届いて使える" do
    freeze_time
    enter_id(@user.login_name)
    travel 61.seconds
    enter_id(@user.login_name)

    assert_emails(1) { enter_code(mailed_code) }
    assert_redirected_to tablets_menu_index_path
  end

  test "番号の有効期限は送信から数える" do
    freeze_time
    enter_id(@user.login_name)
    travel 9.minutes
    code = mailed_code
    travel 9.minutes
    enter_code(code)

    assert_redirected_to tablets_menu_index_path
  end

  test "送信から1分を過ぎて入れ直すと新しい番号が届く" do
    freeze_time
    enter_id(@user.login_name)
    old_code = mailed_code
    travel 61.seconds
    enter_id(@user.login_name)

    new_code = nil
    assert_emails(1) { new_code = mailed_code }
    unless old_code == new_code
      enter_code(old_code)
      assert_response :unprocessable_content
    end
    enter_code(new_code)
    assert_redirected_to tablets_menu_index_path
  end

  test "ログイン後すぐに入り直しても番号が届く" do
    freeze_time
    enter_id(@user.login_name)
    enter_code(mailed_code)
    assert_redirected_to tablets_menu_index_path

    get new_tablets_session_path, headers: HEADERS
    assert_nil session[:user_id]
    enter_id(@user.login_name)
    assert_emails(1) { enter_code(mailed_code) }
    assert_redirected_to tablets_menu_index_path
  end

  test "同一IPからの大量要求では発行せず、画面の進み方は変えない" do
    Tablets::IdLoginsController::THROTTLE_LIMIT.times { TabletLoginChallenge.create!(ip_address: "1.1.1.1") }

    assert_no_difference "TabletLoginChallenge.count" do
      assert_no_enqueued_jobs { enter_id(@user.login_name) }
    end
    enter_code("123456")

    assert_response :unprocessable_content
  end

  test "IDを入力せずに番号だけ送ってもログインできない" do
    enter_code("123456")

    assert_response :unprocessable_content
    assert_nil session[:user_id]
  end

  test "ブラックリストIPは拒否される" do
    headers = { "REMOTE_ADDR" => "4.4.4.4" }

    assert_no_difference "TabletLoginChallenge.count" do
      post tablets_id_login_path, params: { login_name: @user.login_name }, headers: headers
    end
    assert_response :service_unavailable

    get edit_tablets_id_login_path, headers: headers
    assert_response :service_unavailable
  end

  private

  def enter_id(login_name)
    post tablets_id_login_path, params: { login_name: login_name }, headers: HEADERS
    assert_redirected_to edit_tablets_id_login_path
  end

  def enter_code(code)
    patch tablets_id_login_path, params: { otp: code }, headers: HEADERS
  end

  def mailed_code
    perform_enqueued_jobs(only: TabletLoginCodeDeliverJob)
    ActionMailer::Base.deliveries.last.body.decoded[/^\d{6}$/]
  end

  def failed_body(login_name)
    enter_id(login_name)
    enter_code("000000")
    assert_response :unprocessable_content
    assert_nil session[:user_id]
    normalized_body
  end

  # リクエストごとに変わるCSRFトークンなどを除く
  def normalized_body
    response.body.gsub(/(name="(?:csrf-token|authenticity_token)"[^>]*(?:content|value)=")[^"]*/, '\1')
      .gsub(/nonce="[^"]*"/, "")
  end
end
