# IPアドレス認証の認証番号を発行し、LINEまたはメールで送る(#1426)。
# 番号がジョブの引数に残らないよう、発行もこのジョブの中で行う。
class IpConfirmationCodeDeliverJob < ApplicationJob
  queue_as :default
  # 利用者が画面の前で待っているため、ニュース取得などのジョブより先に処理する
  queue_with_priority(-10)

  def perform(ip_list_id)
    ip = IpList.find_by(id: ip_list_id)
    token = ip&.issue_token!
    return if token.nil?

    user = ip.created_user
    if user.linable?
      LineHookService.push_message(
        user.line_id, I18n.t("line_authentication", token: token),
        retry_key: SecureRandom.uuid, channel_access_token: user.line_channel_access_token
      )
    else
      UserMailer.ip_confirmation(ip, token).deliver_now
    end
  end
end
