# タブレットのID入力によるログイン(#1423)の、番号入力待ちの状態を持つ。
# IDの有無を画面から推測されないよう、IDが存在しない場合も user_id が空のレコードを作る。
# == Schema Information
#
# Table name: tablet_login_challenges(タブレットログイン番号認証)
#
#  id                                        :bigint           not null, primary key
#  consumed_at(使用日時)                     :datetime
#  expires_at(有効期限)                      :datetime         not null
#  hashed_code(ハッシュ化認証番号)           :string(64)       default(""), not null
#  ip_address(発行元IPアドレス)              :inet             not null
#  sent_at(認証番号送信日時)                 :datetime
#  token(認証識別子)                         :string(36)       not null
#  created_at                                :datetime         not null
#  updated_at                                :datetime         not null
#  user_id(利用者(IDが存在しない場合はNULL)) :integer
#
# Indexes
#
#  index_tablet_login_challenges_on_ip_address_and_created_at  (ip_address,created_at)
#  index_tablet_login_challenges_on_token                      (token) UNIQUE
#  index_tablet_login_challenges_on_user_id_and_sent_at        (user_id,sent_at)
#
class TabletLoginChallenge < ApplicationRecord
  EXPIRES_IN = 10.minutes
  # 同じ利用者へ続けて認証番号を送らない間隔
  RESEND_INTERVAL = 1.minute

  belongs_to :user, optional: true

  validates :token, presence: true, uniqueness: true

  before_validation :ensure_token, on: :create
  before_validation :ensure_expires_at, on: :create

  scope :created_from_ip_since, lambda { |ip_address, since|
    where(ip_address: ip_address).where(created_at: since..)
  }
  scope :deletable, ->(now: Time.current) { where(expires_at: ...(now - 1.day)) }

  def usable?
    consumed_at.nil? && expires_at >= Time.current
  end

  # 認証番号を発行して返す。送る必要がない、または送れないときは nil を返す。
  def issue_code!
    owner = user
    return if owner.nil?

    owner.with_lock do
      reload
      next unless usable? && sent_at.nil? && code_deliverable?
      next if recently_sent_to_user?

      code = SecureRandom.random_number(10**6).to_s.rjust(6, "0")
      update!(hashed_code: digest(code), sent_at: Time.current, expires_at: EXPIRES_IN.from_now)
      code
    end
  end

  # IDを入力し直したときに、この認証を打ち切る。続けて使うべきときは打ち切らずに false を返す。
  # 送信制限は送信日時から数えるため、制限中に新しい認証へ切り替えると、届いた番号も再送も使えなくなる。
  # 打ち切ると、まだ動いていない送信ジョブは番号を送らない。
  def discard_for_retry!
    (user || self).with_lock do
      reload
      next false if usable? && (sent_at || created_at) > RESEND_INTERVAL.ago

      update!(expires_at: 1.second.ago) if usable?
      true
    end
  end

  # 番号が正しければ使用済みにして利用者を返す。失敗の理由は区別せず nil を返す。
  # 失敗回数はPCのパスワードログインと共用し、上限に達するとロックされる。
  def authenticate!(code)
    owner = user
    return if owner.nil?

    owner.with_lock do
      reload
      next unless usable?

      owner.unlock_if_expired!
      next if owner.login_locked?

      if valid_code?(owner, code.to_s.strip)
        update!(consumed_at: Time.current)
        owner.reset_login_failures!
        owner
      else
        owner.register_failed_login!
        nil
      end
    end
  end

  private

  # 認証アプリが有効な利用者には番号を送らない
  def code_deliverable?
    !user.otp_enabled && !user.login_locked? && (user.linable? || user.mailable?)
  end

  # ログインに使われた番号は、本人が受け取れているため制限の対象にしない
  def recently_sent_to_user?
    self.class.exists?(user_id: user_id, sent_at: RESEND_INTERVAL.ago.., consumed_at: nil)
  end

  def valid_code?(owner, code)
    return owner.totp_verify?(code) if owner.otp_enabled
    return false if hashed_code.blank?

    ActiveSupport::SecurityUtils.secure_compare(hashed_code, digest(code))
  end

  # 6桁の番号は単純なハッシュでは逆算できるため、サーバーの秘密鍵を使う
  def digest(code)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "#{token}:#{code}")
  end

  def ensure_token
    self.token ||= SecureRandom.uuid
  end

  def ensure_expires_at
    self.expires_at ||= EXPIRES_IN.from_now
  end
end
