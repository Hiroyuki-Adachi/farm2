# LINE Webhookの署名(X-Line-Signature)を検証する(#1246)。
# 署名は、加工前のリクエストボディをチャネルシークレットでHMAC-SHA256にかけ、Base64にした値。
class LineSignatureVerifier
  def self.valid?(body, signature)
    channel_secrets.any? do |secret|
      expected = Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', secret, body))
      ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    end
  end

  # グローバル設定(credentials)と、各組織に設定されたチャネルシークレット。
  # 1つも設定されていなければ、署名付きのリクエストはすべて不正として扱う。
  def self.channel_secrets
    [
      Rails.application.credentials.dig(:line, :channel_secret),
      *Organization.where.not(line_channel_secret: nil).map(&:line_channel_secret)
    ].compact_blank.uniq
  end
  private_class_method :channel_secrets
end
