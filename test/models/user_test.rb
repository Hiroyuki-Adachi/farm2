# == Schema Information
#
# Table name: users(利用者マスタ)
#
#  id(利用者マスタ)                                         :integer          not null, primary key
#  calendar_term(期(カレンダー))                            :integer          default(2018), not null
#  failed_login_attempts(ログイン失敗回数)                  :integer          default(0), not null
#  locked_at(ログインロック日時)                            :datetime
#  login_name(ログイン名)                                   :string(12)       not null
#  mail(メールアドレス)                                     :string(255)      default(""), not null
#  mail_confirmation_expired_at(メールアドレス確認有効期限) :datetime
#  mail_confirmation_token(メールアドレス確認トークン)      :string(64)
#  mail_confirmed_at(メールアドレス確認日時)                :datetime
#  otp_enabled(2段階認証フラグ)                             :boolean          default(FALSE), not null
#  otp_last_used_at(2段階認証 最終使用日時)                 :datetime
#  otp_secret(2段階認証 秘密鍵)                             :json
#  password_digest(パスワード)                              :string(128)      not null
#  push_notification_permission(通知許可状態)               :string           default("default"), not null
#  push_notification_requested_at(通知許可確認日時)         :datetime
#  term(期)                                                 :integer          default(0), not null
#  theme(画面テーマ)                                        :integer          default("light"), not null
#  token(アクセストークン)                                  :string(36)       default(""), not null
#  created_at                                               :datetime         not null
#  updated_at                                               :datetime         not null
#  line_id                                                  :string(50)       default(""), not null
#  organization_id(組織)                                    :integer          default(0), not null
#  permission_id(権限)                                      :integer          default("visitor"), not null
#  worker_id(作業者)                                        :integer
#
# Indexes
#
#  index_users_on_login_name            (login_name) UNIQUE
#  index_users_on_worker_id             (worker_id) UNIQUE
#  ix_users_on_mail                     (mail) UNIQUE WHERE ((mail)::text <> ''::text)
#  ix_users_on_mail_confirmation_token  (mail_confirmation_token) UNIQUE WHERE (mail_confirmation_token IS NOT NULL)
#  ix_users_token                       (token) UNIQUE
#
require 'test_helper'
require "rotp"

class UserTest < ActiveSupport::TestCase
  setup do
    @admin   = users(:users1)
    @manager = users(:user_manager)
    @checker = users(:user_checker)
    @user    = users(:user_user)
    @visitor = users(:user_visitor)
  end

  test "メールアドレス設定" do
    user = users(:user_manager)
    user.mail = 'user@example.com'
    user.save!

    assert_not_nil user.mail_confirmation_token
    assert_not_nil user.mail_confirmation_expired_at
    assert_operator user.mail_confirmation_expired_at, :>, Time.current
    assert_nil user.mail_confirmed_at
    assert_equal :pending, user.current_mail_status
  end

  test "メールアドレス承認(OK)" do
    user = users(:user_manager)
    user.mail = 'user_ok@example.com'
    user.save!

    result = user.mail_confirm!(user.mail_confirmation_token)

    assert result
    assert_not_nil user.mail_confirmed_at
    assert_equal user.worker.pc_mail, user.mail
    assert_equal :confirmed, user.current_mail_status
  end

  test "メールアドレス承認(NG)" do
    user = users(:user_manager)
    user.mail = 'user_ng@example.com'
    user.save!

    result = user.mail_confirm!("invalid_token")

    assert_not result
    assert_nil user.mail_confirmed_at
    assert_equal :pending, user.current_mail_status
  end

  test "メールアドレス承認(期限無し)" do
    user = users(:user_manager)
    user.mail = 'user_nil@example.com'
    user.save!
    user.update_column(:mail_confirmation_expired_at, nil)

    result = user.mail_confirm!(user.mail_confirmation_token)

    assert_not result
    assert_nil user.mail_confirmed_at
    assert_equal :pending, user.current_mail_status
  end

  test "メールアドレス承認(期限切れ)" do
    user = users(:user_manager)
    user.mail = 'user_expired@example.com'
    user.save!
    user.update_column(:mail_confirmation_expired_at, 1.day.ago)

    result = user.mail_confirm!(user.mail_confirmation_token)

    assert_not result
    assert_nil user.mail_confirmed_at
    assert_equal :expired, user.current_mail_status
  end

  test "メールアドレス削除(確認関連フィールドもクリアされる)" do
    user = users(:user_manager)
    user.mail = 'user_delete@example.com'
    user.save!
    user.mail_confirm!(user.mail_confirmation_token)
    assert user.mail_confirmed_at.present?

    user.mail = ''
    user.save!

    assert_nil user.mail_confirmation_token
    assert_nil user.mail_confirmation_expired_at
    assert_nil user.mail_confirmed_at
    assert_equal :not_entered, user.current_mail_status
  end

  test "メールアドレス(不正な形式はNG)" do
    user = users(:user_manager)
    user.mail = 'invalid-mail-address'

    assert_not user.valid?
    assert_includes user.errors[:mail], 'は不正な値です'
  end

  test "メールアドレス(重複はNG)" do
    user = users(:user_manager)
    user.mail = users(:users1).mail

    assert_not user.valid?
    assert_includes user.errors[:mail], 'はすでに存在します'
  end

  test "メールアドレス(空欄はOK)" do
    user = users(:user_manager)
    user.mail = ''

    assert user.valid?
  end

  test "権限別の判定" do
    {
      admin: @admin,
      manager: @manager,
      checker: @checker,
      user: @user,
      visitor: @visitor
    }.each do |role, u|
      assert_equal role == :admin,   u.admin?,   "#{role} admin?"
      assert_equal role == :manager, u.manager?, "#{role} manager?"
      assert_equal role == :checker, u.checker?, "#{role} checker?"
      assert_equal role == :user,    u.user?,    "#{role} user?"
      assert_equal role == :visitor, u.visitor?, "#{role} visitor?"
    end
  end

  test "権限の複合判定" do
    assert @admin.userable?
    assert @manager.userable?
    assert @checker.userable?
    assert @user.userable?
    assert_not @visitor.userable?

    assert @admin.manageable?
    assert @manager.manageable?
    assert_not @checker.manageable?
    assert_not @user.manageable?
    assert_not @visitor.manageable?

    assert @admin.checkable?
    assert @manager.checkable?
    assert @checker.checkable?
    assert_not @user.checkable?
    assert_not @visitor.checkable?
  end

  test "ログイン失敗回数が閾値未満ならロックしない" do
    assert_changes -> { @user.reload.failed_login_attempts }, from: 0, to: 1 do
      @user.register_failed_login!
    end
    assert_nil @user.reload.locked_at
    assert_not @user.login_locked?
  end

  test "ログイン失敗回数が閾値に達するとロックする" do
    (User::MAX_FAILED_LOGIN_ATTEMPTS - 1).times { @user.register_failed_login! }

    assert_changes -> { @user.reload.locked_at.present? }, from: false, to: true do
      @user.register_failed_login!
    end
    assert_equal User::MAX_FAILED_LOGIN_ATTEMPTS, @user.reload.failed_login_attempts
    assert @user.login_locked?
  end

  test "ロック期限切れなら自動解除される" do
    @user.update!(failed_login_attempts: User::MAX_FAILED_LOGIN_ATTEMPTS, locked_at: (User::LOGIN_LOCKOUT_DURATION + 1.minute).ago)

    assert_changes -> { @user.reload.failed_login_attempts }, from: User::MAX_FAILED_LOGIN_ATTEMPTS, to: 0 do
      assert @user.unlock_if_expired!
    end
    assert_nil @user.reload.locked_at
    assert_not @user.reload.login_locked?
  end

  test "ログイン成功でロック情報をリセットする" do
    @user.update!(failed_login_attempts: 3, locked_at: Time.current)

    @user.reset_login_failures!

    assert_equal 0, @user.reload.failed_login_attempts
    assert_nil @user.locked_at
  end

  test "TOTP対応(フラグ設定)" do
    user = users(:user_manager)
    user.prepare_totp_secret!
    user.update!(otp_enabled: false)

    assert_not user.otp_enabled
    user.enable_totp!
    assert user.otp_enabled
  end

  test "TOTP対応(秘密鍵準備)" do
    user = users(:user_manager)
    user.update!(otp_secret: nil)
    assert_nil user.otp_secret

    user.prepare_totp_secret!
    assert_not_nil user.otp_secret
    assert_not_nil user.totp
    assert_instance_of ROTP::TOTP, user.totp
    assert_equal user.organization.name, user.totp.issuer
  end

  test "TOTP対応(シークレット生成:nil対応)" do
    user = User.new(otp_secret: nil)
    assert_nil user.totp
  end

  test "TOTP認証(成功時は使った番号の時間枠を保存する)" do
    prepare_totp_user

    freeze_time_at_totp_window(10) do |window|
      assert_equal true, @user.totp_verify?(@user.totp.at(window))
      assert_equal window, @user.reload.otp_last_used_at
    end
  end

  test "TOTP認証(失敗時)" do
    prepare_totp_user

    freeze_time_at_totp_window(10) do |window|
      assert_equal false, @user.totp_verify?(unused_totp_code(window))
      assert_equal false, @user.totp_verify?(nil)
      assert_nil @user.reload.otp_last_used_at
    end
  end

  test "TOTP認証(前回の成功から30秒以内でも次の時間枠の番号なら成功する)" do
    prepare_totp_user

    freeze_time_at_totp_window(29) do |window|
      assert @user.totp_verify?(@user.totp.at(window))

      travel_to window + 31.seconds
      assert_equal true, @user.totp_verify?(@user.totp.at(window + 30.seconds))
      assert_equal window + 30.seconds, @user.reload.otp_last_used_at
    end
  end

  test "TOTP認証(使用済みの番号はずれの許容範囲内でも再使用できない)" do
    prepare_totp_user

    freeze_time_at_totp_window(0) do |window|
      code = @user.totp.at(window)
      assert @user.totp_verify?(code)

      [0, 29, 31, 59].each do |seconds|
        travel_to window + seconds.seconds
        assert_equal false, @user.totp_verify?(code), "#{seconds}秒後に再使用できてしまう"
      end
      assert_equal window, @user.reload.otp_last_used_at
    end
  end

  test "TOTP認証(使用済みの時間枠より前の番号は使えない)" do
    prepare_totp_user

    freeze_time_at_totp_window(10) do |window|
      assert @user.totp_verify?(@user.totp.at(window))
      assert_equal false, @user.totp_verify?(@user.totp.at(window - 30.seconds))
    end
  end

  test "TOTP認証(前後30秒のずれを許容する)" do
    prepare_totp_user

    freeze_time_at_totp_window(10) do |window|
      [-30, 0, 30].each do |seconds|
        @user.update!(otp_last_used_at: nil)
        assert_equal true, @user.totp_verify?(@user.totp.at(window + seconds.seconds)), "#{seconds}秒のずれ"
      end

      [-60, 60].each do |seconds|
        @user.update!(otp_last_used_at: nil)
        assert_equal false, @user.totp_verify?(@user.totp.at(window + seconds.seconds)), "#{seconds}秒のずれ"
      end
    end
  end

  test "TOTP認証(古い状態を読み込んだままでも使用済みの番号は使えない)" do
    prepare_totp_user

    freeze_time_at_totp_window(10) do |window|
      stale_user = User.find(@user.id)
      code = @user.totp.at(window)

      assert @user.totp_verify?(code)
      assert_equal false, stale_user.totp_verify?(code)
    end
  end

  test "TOTP認証(TOTPオブジェクトが存在しない場合)" do
    @user.stubs(:totp).returns(nil)

    assert_equal false, @user.totp_verify?("123456")
    assert_nil @user.otp_last_used_at
  end

  test "LINEチャネルのアクセストークンは組織の設定を返す" do
    user = users(:user_line_id_already_exists)
    user.organization.update!(line_channel_access_token: "org-token-1244")
    stub_line_friend

    assert_equal "org-token-1244", user.reload.line_channel_access_token
  end

  test "組織にLINEチャネルが未設定ならアクセストークンはnil" do
    user = users(:user_line_id_already_exists)
    user.organization.update!(line_channel_access_token: "")

    assert_nil user.reload.line_channel_access_token
  end

  test "組織のLINEチャネルを友だち追加していなければアクセストークンはnil" do
    user = users(:user_line_id_already_exists)
    user.organization.update!(line_channel_access_token: "org-token-1244")
    stub_line_friend(friend: false)

    assert_nil user.reload.line_channel_access_token
  end

  test "LINE未連携ならチャネルを問い合わせずアクセストークンはnil" do
    user = users(:user_line_id_already_exists)
    user.organization.update!(line_channel_access_token: "org-token-1244")
    user.update_columns(line_id: "") # rubocop:disable Rails/SkipsModelValidations
    LineHookService.expects(:friend?).never

    assert_nil user.reload.line_channel_access_token
  end

  private

  def prepare_totp_user
    # 番号が偶然一致しないよう、秘密鍵は固定する
    @user.update!(otp_secret: "JBSWY3DPEHPK3PXP", otp_enabled: true, otp_last_used_at: nil)
  end

  # 番号が切り替わる時刻から seconds 秒後に時刻を固定し、その時間枠の開始時刻を渡す
  def freeze_time_at_totp_window(seconds)
    window = Time.zone.local(2026, 12, 20, 10, 0, 0)
    travel_to(window + seconds.seconds) { yield window }
  end

  def unused_totp_code(window)
    valid_codes = [-30, 0, 30].map { |seconds| @user.totp.at(window + seconds.seconds) }
    %w[000000 111111 222222 333333].find { |code| valid_codes.exclude?(code) }
  end
end
