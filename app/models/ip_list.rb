# == Schema Information
#
# Table name: ip_lists(IPアドレスリスト)
#
#  id                                    :bigint           not null, primary key
#  block_count(ブロック回数)             :integer          default(0), not null
#  confirmation_expired_at(確認有効期限) :datetime
#  created_by(作成者)                    :integer          default(0), not null
#  expired_on(有効期限)                  :date
#  hashed_token(ハッシュ化トークン)      :string(64)       default(""), not null
#  ip_address(IP Address)                :inet             not null
#  mail(メールアドレス)                  :string(255)      default(""), not null
#  white_flag(ホワイトリストフラグ)      :boolean          default(FALSE), not null
#  created_at                            :datetime         not null
#  updated_at                            :datetime         not null
#
# Indexes
#
#  ixdex_ip_lists_on_ip_address  (ip_address) UNIQUE
#
class IpList < ApplicationRecord
  BLOCK_LIMIT = 3
  CONFIRMATION_EXPIRES_IN = 10.minutes
  # 同じ利用者へ続けて認証番号を送らない間隔
  RESEND_INTERVAL = 1.minute
  LOCAL_ADDRESSES = [
    IPAddr.new('127.0.0.1/32'),      # IPv4 local host
    IPAddr.new('10.0.0.0/8'),        # IPv4 private network(class A)
    IPAddr.new('172.16.0.0/12'),     # IPv4 private network(class B)
    IPAddr.new('192.168.0.0/16'),    # IPv4 private network(class C)
    IPAddr.new('::1/128'),           # IPv6 local host
    IPAddr.new('fc00::/7'),          # IPv6 unique local addresses
    IPAddr.new('fe80::/10')          # IPv6 link-local addresses
  ].freeze

  belongs_to :created_user, class_name: 'User', foreign_key: 'created_by'

  scope :whites, lambda {
    where('expired_on IS NOT NULL AND expired_on >= ?', Date.today)
      .where(white_flag: true)
      .pluck(:ip_address)
  }

  scope :blacks, lambda {
    where(white_flag: false, expired_on: nil)
      .where(block_count: BLOCK_LIMIT..)
      .pluck(:ip_address)
  }

  scope :active, lambda {
    where("current_timestamp <= confirmation_expired_at")
      .where(expired_on: nil)
  }

  def token=(value)
    @token = value
    self.hashed_token = Digest::SHA256.hexdigest(value)
  end

  attr_reader :token

  def authenticate?(token)
    ActiveSupport::SecurityUtils.secure_compare(hashed_token, Digest::SHA256.hexdigest(token.to_s))
  end

  # 番号の確認待ちで、有効期限内か
  def confirming?
    white_flag && expired_on.nil? && confirmation_expired_at.present? && confirmation_expired_at >= Time.current
  end

  # 認証番号を発行して返す。送る必要がない、または送れないときは nil を返す。
  def issue_token!
    owner = created_user
    return if owner.nil?

    owner.with_lock do
      lock!
      next unless created_by == owner.id && confirming? && hashed_token.blank? && token_deliverable?(owner)

      self.token = SecureRandom.random_number(10**6).to_s.rjust(6, '0')
      update!(confirmation_expired_at: CONFIRMATION_EXPIRES_IN.from_now)
      token
    end
  end

  # 番号が正しければIPアドレスを登録して利用者を返す。失敗の理由は区別せず nil を返す。
  # 失敗回数はPCのパスワードログイン、タブレットのID認証と共用し、上限に達するとロックされる(#1426)。
  def confirm!(code)
    owner = created_user
    return if owner.nil?

    owner.with_lock do
      lock!
      next unless created_by == owner.id && confirming?

      owner.unlock_if_expired!
      next if owner.login_locked?

      if valid_code?(owner, code.to_s.strip)
        updated_expired_on
        owner.reset_login_failures!
        owner
      else
        owner.register_failed_login!
        nil
      end
    end
  end

  def updated_expired_on
    update(expired_on: Time.now.advance(months: 1).to_date)
  end

  def recently_started_by?(user)
    confirming? && created_by == user&.id.to_i &&
      confirmation_expired_at > (CONFIRMATION_EXPIRES_IN - RESEND_INTERVAL).from_now
  end

  def self.block_ip!(ip_address)
    return if LOCAL_ADDRESSES.any? { |ip| ip.include?(ip_address) }

    ip = find_or_initialize_by(ip_address: ip_address)
    ip.white_flag = false
    ip.block_count += 1
    ip.save
  end

  # 番号の確認を始める。番号は issue_token! で発行する。
  # IDの有無を画面から推測されないよう、IDが存在しない場合(user が nil)も確認待ちにする。
  def self.start_confirmation!(ip_address, user)
    return if LOCAL_ADDRESSES.any? { |ip| ip.include?(ip_address) }

    ip = find_or_initialize_by(ip_address: ip_address)
    # 戻って同じIDを入れ直したときに、送信済みの番号をそのまま使えるようにする
    return ip if ip.recently_started_by?(user)

    ip.update!(
      white_flag: true, hashed_token: '', expired_on: nil,
      created_by: user&.id.to_i, mail: user&.login_name.to_s,
      confirmation_expired_at: CONFIRMATION_EXPIRES_IN.from_now
    )
    ip
  end

  def self.white_list
    LOCAL_ADDRESSES | whites.map { |ip| to_ip_addr(ip) }
  end

  def self.black_list
    blacks.map { |ip| to_ip_addr(ip) }
  end

  def self.find_valid(id, remote_ip)
    active.find_by(id: id, ip_address: remote_ip, white_flag: true)
  end

  # ip_addressがinet型ならIPAddr、移行前のstring型ならStringでpluckされるため両対応する
  def self.to_ip_addr(ip)
    ip.is_a?(String) ? IPAddr.new(ip) : ip
  end
  private_class_method :to_ip_addr

  private

  # 認証アプリが有効な利用者には番号を送らない
  def token_deliverable?(owner)
    !owner.otp_enabled && !owner.login_locked? && (owner.linable? || owner.mailable?)
  end

  def valid_code?(owner, code)
    owner.otp_enabled ? owner.totp_verify?(code) : authenticate?(code)
  end
end
