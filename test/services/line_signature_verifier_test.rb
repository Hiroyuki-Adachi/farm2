require "test_helper"

class LineSignatureVerifierTest < ActiveSupport::TestCase
  # LINE公式ドキュメントに載っている検証用の値
  # https://developers.line.biz/ja/docs/messaging-api/verify-webhook-signature/
  OFFICIAL_SECRET = "8c570fa6dd201bb328f1c1eac23a96d8".freeze
  OFFICIAL_BODY = '{"destination":"U8e742f61d673b39c7fff3cecb7536ef0","events":[]}'.freeze
  OFFICIAL_SIGNATURE = "GhRKmvmHys4Pi8DxkF4+EayaH0OqtJtaZxgTD9fMDLs=".freeze

  setup do
    @organization = organizations(:org)
    @organization.update!(line_channel_secret: OFFICIAL_SECRET)
  end

  test "公式ドキュメントの例の署名を正しいと判定する" do
    assert LineSignatureVerifier.valid?(OFFICIAL_BODY, OFFICIAL_SIGNATURE)
  end

  test "ボディが1文字でも違えば不正と判定する" do
    assert_not LineSignatureVerifier.valid?("#{OFFICIAL_BODY} ", OFFICIAL_SIGNATURE)
  end

  test "別のシークレットで作った署名は不正と判定する" do
    assert_not LineSignatureVerifier.valid?(OFFICIAL_BODY, sign(OFFICIAL_BODY, "other_secret"))
  end

  test "グローバル設定のシークレットでも検証できる" do
    @organization.update!(line_channel_secret: nil)
    Rails.application.credentials.stubs(:dig).with(:line, :channel_secret).returns("global_secret")

    assert LineSignatureVerifier.valid?(OFFICIAL_BODY, sign(OFFICIAL_BODY, "global_secret"))
  end

  test "シークレットが1つも無ければ不正と判定する" do
    Organization.find_each { |organization| organization.update!(line_channel_secret: nil) }
    Rails.application.credentials.stubs(:dig).with(:line, :channel_secret).returns(nil)

    assert_not LineSignatureVerifier.valid?(OFFICIAL_BODY, OFFICIAL_SIGNATURE)
  end

  private

  def sign(body, secret)
    Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", secret, body))
  end
end
