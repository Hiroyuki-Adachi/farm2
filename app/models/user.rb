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
require "rotp"
class User < ApplicationRecord
  MAX_FAILED_LOGIN_ATTEMPTS = 5
  LOGIN_LOCKOUT_DURATION = 15.minutes

  before_create :set_token
  before_update :clear_mail_fields, if: :mail_changed?
  after_update :set_pc_mail, if: -> { saved_change_to_mail_confirmed_at? && mail_confirmed_at.present? }
  before_destroy :prevent_last_admin_destroy, prepend: true

  has_secure_password
  encrypts :otp_secret

  enum :permission_id, { visitor: 0, user: 1, checker: 2, manager: 3, admin: 9 }
  enum :theme, { light: 0, dark: 1, auto: 2 }

  scope :linable, -> { where.not(line_id: '') }
  scope :without_line, -> { where(line_id: '') }
  scope :mailable, -> { where("BTRIM(mail) <> ''").where.not(mail_confirmed_at: nil) }
  scope :mail_notifiable, -> { without_line.mailable }
  scope :web_push_notifiable, lambda {
    without_line.where.not(id: mail_notifiable.select(:id))
      .where(id: WebPushSubscription.select(:user_id))
  }
  scope :for_organization, lambda { |organization|
    where(organization_id: organization.is_a?(Organization) ? organization.id : organization)
  }

  belongs_to :worker
  belongs_to :organization

  has_many :calendar_work_kinds, dependent: :destroy
  has_many :user_words, dependent: :destroy
  has_many :user_topics, dependent: :destroy
  has_many :web_push_subscriptions, dependent: :destroy
  has_many :print_jobs, foreign_key: :requested_by_id, inverse_of: :requested_by, dependent: :nullify
  has_many :topics, through: :user_topics

  accepts_nested_attributes_for :user_words

  validates :login_name, uniqueness: true
  validates :password, length: { maximum: ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED }
  validates :push_notification_permission, inclusion: { in: %w[default granted denied unsupported] }
  validates :mail, format: { with: URI::MailTo::EMAIL_REGEXP }, uniqueness: true, allow_blank: true
  validate :prevent_last_admin_demotion, if: :removing_admin_permission?

  def login_name=(value)
    super(value.downcase)
  end

  def userable?
    admin? || manager? || checker? || user?
  end

  def manageable?
    admin? || manager?
  end

  def checkable?
    admin? || manager? || checker?
  end

  def mail_confirmed?
    mail_confirmed_at.present?
  end

  def mail_confirm!(mail_confirmation_token)
    return false if self.mail_confirmation_token != mail_confirmation_token
    return false if mail_confirmation_expired_at.nil? || mail_confirmation_expired_at < Time.current

    update(mail_confirmed_at: Time.current)
  end

  def self.find_by_mail(mail)
    User.where.not(mail_confirmed_at: nil).find_by(mail: mail)
  end

  def linable?
    line_id.present?
  end

  # #1199 LINE送信元チャネルのアクセストークン。
  # 組織にチャネルが設定されていなければ nil を返し、LineHookService がグローバル設定へフォールバックする。
  # 組織のチャネルを友だち追加していない利用者には push が届かないため、そのときも nil を返す。
  def line_channel_access_token
    token = organization&.line_channel_access_token.presence
    return unless token && linable?

    token if LineHookService.friend?(line_id, channel_access_token: token)
  end

  def mailable?
    mail.present? && mail_confirmed?
  end

  def topic_delivery_enabled?
    return user_words.any? { |user_word| delivery_enabled_user_word?(user_word) } if new_record? || user_words.loaded?

    topic_delivery_words.exists?
  end

  def login_locked?
    locked_at.present? && locked_at > LOGIN_LOCKOUT_DURATION.ago
  end

  def unlock_if_expired!
    unlocked = false

    with_lock do
      reload
      next if locked_at.blank?
      next if login_locked?

      reset_login_failures!
      unlocked = true
    end

    unlocked
  end

  def register_failed_login!
    with_lock do
      now = Time.current
      new_failed_login_attempts = failed_login_attempts.to_i + 1
      new_locked_at = new_failed_login_attempts >= MAX_FAILED_LOGIN_ATTEMPTS ? now : locked_at

      update_columns(
        failed_login_attempts: new_failed_login_attempts,
        locked_at: new_locked_at,
        updated_at: now
      )

      self.failed_login_attempts = new_failed_login_attempts
      self.locked_at = new_locked_at
    end
  end

  def reset_login_failures!
    update_columns(failed_login_attempts: 0, locked_at: nil, updated_at: Time.current)
  end

  def push_notification_granted?
    push_notification_permission == "granted"
  end

  def current_mail_status
    return :not_entered if mail.blank?
    return :confirmed if mail_confirmed_at.present?
    return :expired if mail_confirmation_expired_at.present? && mail_confirmation_expired_at < Time.current

    :pending
  end

  def totp
    return if otp_secret.blank?

    ROTP::TOTP.new(otp_secret, issuer: organization.name)
  end

  # 番号の再使用は、経過時間ではなく番号の時間枠で防ぐ(#1425)。
  # otp_last_used_at には認証した時刻ではなく、使った番号の時間枠の開始時刻を保存する。
  # 同時に送信されても同じ番号を2回使えないよう、判定から保存までを行ロックの中で行う。
  def totp_verify?(code)
    return false if totp.blank?

    with_lock do
      used_at = totp.verify(code.to_s, drift_behind: 30, drift_ahead: 30, after: otp_last_used_at)
      next false if used_at.nil?

      update_columns(otp_last_used_at: Time.zone.at(used_at), updated_at: Time.current)
      true
    end
  end

  def prepare_totp_secret!
    update!(otp_secret: ROTP::Base32.random_base32) unless otp_enabled
  end

  def enable_totp!
    update!(otp_enabled: true) if otp_secret.present?
  end

  def destroy_totp!
    update!(otp_enabled: false, otp_secret: nil, otp_last_used_at: nil)
  end

  private

  def removing_admin_permission?
    will_save_change_to_permission_id?(from: "admin") && !admin?
  end

  def prevent_last_admin_demotion
    Organization.lock.find(organization_id)
    errors.add(:base, :last_admin) unless another_admin_exists?
  end

  def prevent_last_admin_destroy
    return unless admin?
    return if destroyed_by_association

    Organization.lock.find(organization_id)
    return if another_admin_exists?

    errors.add(:base, :last_admin)
    throw(:abort)
  end

  def another_admin_exists?
    User.for_organization(organization_id).admin.where.not(id: id).exists?
  end

  def delivery_enabled_user_word?(user_word)
    user_word.pc_flag? || user_word.sp_flag? ||
      (user_word.line_flag? && linable?) || (user_word.mail_flag? && mailable?)
  end

  def topic_delivery_words
    delivery_words = user_words.where(pc_flag: true).or(user_words.where(sp_flag: true))
    delivery_words = delivery_words.or(user_words.where(line_flag: true)) if linable?
    delivery_words = delivery_words.or(user_words.where(mail_flag: true)) if mailable?
    delivery_words
  end

  def set_token
    self.token = SecureRandom.uuid
  end

  def clear_mail_fields
    if mail.present?
      self.mail_confirmation_token = SecureRandom.uuid
      self.mail_confirmation_expired_at = 1.day.from_now
    else
      self.mail_confirmation_token = nil
      self.mail_confirmation_expired_at = nil
    end
    self.mail_confirmed_at = nil
  end

  def set_pc_mail
    worker.update(pc_mail: mail) if mail.present? && worker.present? && worker.pc_mail.blank?
  end
end
