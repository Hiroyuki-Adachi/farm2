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
require "test_helper"

class IpListTest < ActiveSupport::TestCase
  setup do
    @user = users(:users1)
  end

  test "ブラックリスト(登録)" do
    assert_difference('IpList.count') do
      IpList.block_ip!('1.2.3.4')
    end

    ip = IpList.last
    assert_equal '1.2.3.4', ip.ip_address.to_s
    assert_equal false, ip.white_flag
    assert_equal 1, ip.block_count

    assert_no_difference('IpList.count') do
      IpList.block_ip!('1.2.3.4')
    end

    ip = IpList.last
    assert_equal '1.2.3.4', ip.ip_address.to_s
    assert_equal 2, ip.block_count
  end

  test "ブラックリスト(ローカルIP除外)" do
    assert_empty IpList.where(ip_address: '127.0.0.1', white_flag: false)

    assert_no_difference('IpList.count') do
      IpList.block_ip!('127.0.0.1')
    end
  end

  test "番号確認(開始)" do
    ip = nil
    assert_difference('IpList.count') do
      ip = IpList.start_confirmation!('2.3.4.5', @user)
    end

    assert_equal '2.3.4.5', ip.ip_address.to_s
    assert_equal true, ip.white_flag
    assert_equal @user.id, ip.created_by
    assert_equal @user.login_name, ip.mail
    assert_empty ip.hashed_token
    assert ip.confirming?
    assert_nil ip.expired_on
    assert_not(IpList.white_list.any? { |white| white.include?('2.3.4.5') })
  end

  test "番号確認(開始)(ローカルIP除外)" do
    assert_no_difference('IpList.count') do
      IpList.start_confirmation!('127.0.0.1', @user)
    end
  end

  test "番号確認(開始)(IDが存在しない場合は認証できない)" do
    ip = IpList.start_confirmation!('2.3.4.5', nil)

    assert ip.confirming?
    assert_nil ip.issue_token!
    assert_nil ip.confirm!("123456")
  end

  test "番号確認(認証)" do
    ip = IpList.start_confirmation!('2.3.4.5', @user)
    token = ip.issue_token!

    assert_match(/\A\d{6}\z/, token)
    assert_nil ip.confirm!(token == "000000" ? "111111" : "000000")
    assert_equal 1, @user.reload.failed_login_attempts
    assert_equal @user, ip.confirm!(token)
    assert_equal 0, @user.reload.failed_login_attempts
    assert(IpList.white_list.any? { |white| white.include?('2.3.4.5') })
  end

  test "番号確認(番号の発行前は空の番号でも認証できない)" do
    ip = IpList.start_confirmation!('2.3.4.5', @user)

    assert_nil ip.confirm!("")
    assert_nil ip.confirm!(nil)
  end

  test "番号確認(有効期限は番号の発行から数える)" do
    freeze_time
    ip = IpList.start_confirmation!('2.3.4.5', @user)
    travel 9.minutes
    token = ip.issue_token!
    travel 9.minutes
    assert ip.confirming?

    travel 2.minutes
    assert_nil ip.confirm!(token)
    assert_equal 0, @user.reload.failed_login_attempts
  end

  test "番号確認(途中で別の利用者の確認に変わった場合は、元の番号で認証できない)" do
    ip = IpList.start_confirmation!('2.3.4.5', @user)
    token = ip.issue_token!
    ip.created_user
    other = users(:user_line_id_already_exists)
    IpList.start_confirmation!('2.3.4.5', other)

    assert_nil ip.confirm!(token)
    assert_equal 0, @user.reload.failed_login_attempts
    assert_equal 0, other.reload.failed_login_attempts
  end
end
