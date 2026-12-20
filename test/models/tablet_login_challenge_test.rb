require "test_helper"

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
class TabletLoginChallengeTest < ActiveSupport::TestCase
  setup do
    @user = users(:users1)
    @challenge = TabletLoginChallenge.create!(user: @user, ip_address: "9.9.9.9")
  end

  test "発行した番号で1回だけ認証できる" do
    code = @challenge.issue_code!
    assert_match(/\A\d{6}\z/, code)
    assert_not_includes @challenge.hashed_code, code

    assert_equal @user, @challenge.authenticate!(code)
    assert_nil @challenge.authenticate!(code)
  end

  test "期限切れの番号では認証できない" do
    code = @challenge.issue_code!
    travel 11.minutes do
      assert_nil @challenge.authenticate!(code)
    end
  end

  test "失敗が続くとロックされ、正しい番号でも認証できない" do
    code = @challenge.issue_code!
    User::MAX_FAILED_LOGIN_ATTEMPTS.times { assert_nil @challenge.authenticate!("x") }

    assert_predicate @user.reload, :login_locked?
    assert_nil @challenge.authenticate!(code)
  end

  test "番号が未発行なら空の番号でも認証できない" do
    assert_nil @challenge.authenticate!("")
  end

  test "同じ利用者へは1分以内に続けて発行しない" do
    assert @challenge.issue_code!
    assert_nil TabletLoginChallenge.create!(user: @user, ip_address: "8.8.8.8").issue_code!

    travel 61.seconds do
      assert TabletLoginChallenge.create!(user: @user, ip_address: "8.8.8.8").issue_code!
    end
  end

  test "認証アプリが有効・連絡先なし・ロック中・利用者なしでは発行しない" do
    assert_nil TabletLoginChallenge.create!(user: nil, ip_address: "9.9.9.9").issue_code!

    @user.update!(otp_enabled: true)
    assert_nil @challenge.issue_code!

    @user.update!(otp_enabled: false, locked_at: Time.current)
    assert_nil @challenge.issue_code!

    @user.update!(locked_at: nil, mail: "")
    assert_nil @challenge.issue_code!
  end

  test "期限から1日過ぎたレコードを削除する" do
    old = TabletLoginChallenge.create!(ip_address: "9.9.9.9", expires_at: 25.hours.ago)
    CleanTabletLoginChallengesJob.perform_now

    assert_not TabletLoginChallenge.exists?(old.id)
    assert TabletLoginChallenge.exists?(@challenge.id)
  end
end
