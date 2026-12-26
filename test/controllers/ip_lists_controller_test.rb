require "test_helper"

class IpListsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  IP_ADDRESS = "5.5.5.5".freeze
  HEADERS = { "REMOTE_ADDR" => IP_ADDRESS }.freeze
  SECRET = "JBSWY3DPEHPK3PXP".freeze

  setup do
    @user = users(:users1)
  end

  test "ID認証画面(ブラックリスト)" do
    headers = { "REMOTE_ADDR" => "4.4.4.4" }

    get new_ip_list_path, headers: headers
    assert_response :service_unavailable

    assert_no_enqueued_jobs { post ip_lists_path, params: { login_name: @user.login_name }, headers: headers }
    assert_response :service_unavailable
  end

  test "ID認証画面(ホワイトリスト・ローカルアドレス)" do
    ["3.3.3.3", "127.0.0.1"].each do |ip_address|
      get new_ip_list_path, headers: { "REMOTE_ADDR" => ip_address }
      assert_redirected_to root_path
    end
  end

  test "ID認証画面" do
    get new_ip_list_path, headers: HEADERS
    assert_response :success
  end

  test "番号入力画面はIPの登録状況にかかわらず表示する" do
    [ip_lists(:ip_white), ip_lists(:ip_black)].each do |ip|
      get edit_ip_list_path(ip), headers: HEADERS
      assert_response :success
    end
  end

  test "メールで届いた番号で認証すると、IPを登録してログインする" do
    ip = enter_id(@user.login_name)
    code = nil
    assert_emails(1) { code = mailed_code }
    enter_code(ip, code)

    assert_redirected_to menu_index_path
    assert_authenticated(ip, @user)
    assert_equal "PC", session[:access_target]
  end

  test "LINEで届いた番号で認証できる(メールは送らない)" do
    @user.update!(line_id: "U0987654321")
    message = nil
    LineHookService.expects(:push_message).once.with { |line_id, text, **| message = text if line_id == "U0987654321" }

    ip = enter_id(@user.login_name)
    assert_no_emails { deliver_code }
    enter_code(ip, message[/^\d{6}$/])

    assert_redirected_to menu_index_path
    assert_authenticated(ip, @user)
  end

  test "認証アプリの番号で認証できる(LINEもメールも送らない)" do
    enable_totp(line_id: "U0987654321")
    LineHookService.expects(:push_message).never

    ip = enter_id(@user.login_name)
    assert_no_emails { deliver_code }
    enter_code(ip, @user.totp.now)

    assert_redirected_to menu_index_path
    assert_authenticated(ip, @user)
  end

  test "認証アプリの使用済みの番号では認証できない" do
    enable_totp
    freeze_time
    code = @user.totp.now
    assert @user.totp_verify?(code)

    enter_code(enter_id(@user.login_name), code)

    assert_confirmation_failed
  end

  test "return_toの指定でタブレットへ遷移する" do
    ip = enter_id(@user.login_name)
    enter_code(ip, mailed_code, return_to: tablets_menu_index_path)

    assert_redirected_to tablets_menu_index_path
    assert_equal "TB", session[:access_target]
  end

  test "return_toの指定がタブレット以外ならメニューへ遷移する" do
    ip = enter_id(@user.login_name)
    enter_code(ip, mailed_code, return_to: homes_path)

    assert_redirected_to menu_index_path
    assert_equal "PC", session[:access_target]
  end

  test "ログイン名は大文字で入力しても認証できる" do
    user = users(:user_line_id_already_exists)

    assert_equal user.id, enter_id(" #{user.login_name.upcase} ").created_by
  end

  test "ログイン時にセッションを作り直す" do
    ip = enter_id(@user.login_name)
    old_session_id = session.id.to_s
    enter_code(ip, mailed_code)

    assert_equal @user.id, session[:user_id]
    assert_not_equal old_session_id, session.id.to_s
  end

  test "IDなし・認証手段なし・番号違い・ロック中・期限切れは同じ応答になる" do
    no_method = users(:user_manager)
    assert_not(no_method.otp_enabled || no_method.linable? || no_method.mailable?)

    bodies = ["unknown", no_method.login_name, @user.login_name].map { |login_name| failed_body(login_name) }

    @user.update!(locked_at: Time.current)
    bodies << failed_body(@user.login_name)
    @user.update!(locked_at: nil, failed_login_attempts: 0)

    ip = enter_id(@user.login_name)
    travel 11.minutes do
      enter_code(ip, "000000")
      bodies << normalized_body
    end

    assert_equal 1, bodies.uniq.size
    assert_includes bodies.first, I18n.t("ip_confirmation.error")
  end

  test "IDが存在しなくてもIPをブロックせず、番号も送らない" do
    (IpList::BLOCK_LIMIT + 1).times { |i| enter_id("unknown#{i}") }
    assert_no_emails { deliver_code }

    assert_equal 0, IpList.find_by(ip_address: IP_ADDRESS).block_count
    get new_ip_list_path, headers: HEADERS
    assert_response :success
  end

  test "メール認証は5回失敗するとロックされ、正しい番号でも認証できない" do
    ip = enter_id(@user.login_name)

    assert_locked_after_failures(ip, mailed_code)
  end

  test "LINE認証は5回失敗するとロックされ、正しい番号でも認証できない" do
    @user.update!(line_id: "U0987654321")
    message = nil
    LineHookService.stubs(:push_message).with { |_line_id, text, **| message = text }
    ip = enter_id(@user.login_name)
    deliver_code

    assert_locked_after_failures(ip, message[/^\d{6}$/])
  end

  test "認証アプリは5回失敗するとロックされ、正しい番号でも認証できない" do
    enable_totp
    freeze_time
    ip = enter_id(@user.login_name)

    assert_locked_after_failures(ip, @user.totp.now)
  end

  test "ロック中は番号を送らない" do
    @user.update!(locked_at: Time.current, failed_login_attempts: User::MAX_FAILED_LOGIN_ATTEMPTS)
    enter_id(@user.login_name)

    assert_no_emails { deliver_code }
  end

  test "認証に成功すると失敗回数がリセットされる" do
    @user.update!(failed_login_attempts: User::MAX_FAILED_LOGIN_ATTEMPTS - 1)
    ip = enter_id(@user.login_name)
    enter_code(ip, mailed_code)

    assert_equal 0, @user.reload.failed_login_attempts
  end

  test "失敗回数はPCのパスワードログインと共用する" do
    @user.update!(failed_login_attempts: User::MAX_FAILED_LOGIN_ATTEMPTS - 1)
    ip = enter_id(@user.login_name)
    enter_code(ip, wrong_code(mailed_code))

    assert @user.reload.login_locked?
  end

  test "1分以内に同じIDを入れ直しても送信済みの番号を使える" do
    freeze_time
    enter_id(@user.login_name)
    code = mailed_code
    travel 59.seconds
    ip = enter_id(@user.login_name)
    assert_no_emails { deliver_code }
    enter_code(ip, code)

    assert_redirected_to menu_index_path
  end

  test "1分を過ぎて入れ直すと新しい番号が届く" do
    freeze_time
    enter_id(@user.login_name)
    deliver_code
    travel 61.seconds
    ip = enter_id(@user.login_name)
    code = nil
    assert_emails(1) { code = mailed_code }
    enter_code(ip, code)

    assert_redirected_to menu_index_path
  end

  test "同一IPから続けて要求すると送信を止め、画面の進み方は変えない" do
    Rails.stubs(:cache).returns(ActiveSupport::Cache::MemoryStore.new)
    freeze_time
    IpListsController::THROTTLE_LIMIT.times { |i| enter_id("unknown#{i}") }

    assert_no_enqueued_jobs { enter_id(@user.login_name) }

    travel 61.seconds
    assert_enqueued_jobs(1) { enter_id(@user.login_name) }
  end

  test "別のIPの番号確認は使えない" do
    ip = enter_id(@user.login_name)
    code = mailed_code
    patch ip_list_path(ip), params: { token: code }, headers: { "REMOTE_ADDR" => "6.6.6.6" }

    assert_confirmation_failed
    assert_nil ip.reload.expired_on
  end

  private

  def enter_id(login_name)
    post ip_lists_path, params: { login_name: login_name }, headers: HEADERS
    ip = IpList.find_by!(ip_address: IP_ADDRESS)
    assert_redirected_to edit_ip_list_path(ip)
    ip
  end

  def enter_code(ip, code, **params)
    patch ip_list_path(ip), params: { token: code, **params }, headers: HEADERS
  end

  def deliver_code
    perform_enqueued_jobs(only: IpConfirmationCodeDeliverJob)
  end

  def mailed_code
    deliver_code
    ActionMailer::Base.deliveries.last.body.decoded[/^\d{6}$/]
  end

  def wrong_code(code)
    code == "000000" ? "111111" : "000000"
  end

  def enable_totp(**attributes)
    @user.update!(otp_enabled: true, otp_secret: SECRET, **attributes)
  end

  def assert_authenticated(ip, user)
    assert_not_nil ip.reload.expired_on
    assert_equal user.id, ip.created_by
    assert_equal user.id, session[:user_id]
  end

  def assert_confirmation_failed
    assert_response :unprocessable_content
    assert_includes response.body, I18n.t("ip_confirmation.error")
    assert_nil session[:user_id]
  end

  def assert_locked_after_failures(ip, code)
    User::MAX_FAILED_LOGIN_ATTEMPTS.times do
      assert_not @user.reload.login_locked?
      enter_code(ip, unused_code(code))
      assert_confirmation_failed
    end
    assert @user.reload.login_locked?

    enter_code(ip, code)
    assert_confirmation_failed
    assert_nil ip.reload.expired_on
  end

  # 認証アプリでは前後の時間枠の番号も有効なため、それらも避ける
  def unused_code(code)
    valid_codes = [code]
    valid_codes += [-30, 0, 30].map { |seconds| @user.totp.at(Time.current + seconds.seconds) } if @user.otp_enabled
    %w[000000 111111 222222 333333 444444].find { |candidate| valid_codes.exclude?(candidate) }
  end

  def failed_body(login_name)
    enter_code(enter_id(login_name), "abcdef")
    assert_confirmation_failed
    normalized_body
  end

  def normalized_body
    response.body.gsub(/name="authenticity_token" value="[^"]*"/, "")
  end
end
