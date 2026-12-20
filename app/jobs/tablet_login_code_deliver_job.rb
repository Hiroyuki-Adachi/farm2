# タブレットログインの認証番号を発行し、LINEまたはメールで送る(#1423)。
# 番号がジョブの引数に残らないよう、発行もこのジョブの中で行う。
class TabletLoginCodeDeliverJob < ApplicationJob
  queue_as :default
  # 利用者が画面の前で待っているため、ニュース取得などのジョブより先に処理する
  queue_with_priority(-10)

  def perform(challenge_id)
    challenge = TabletLoginChallenge.find_by(id: challenge_id)
    code = challenge&.issue_code!
    return if code.nil?

    user = challenge.user
    if user.linable?
      LineHookService.push_message(
        user.line_id, I18n.t("tablet_login.line_message", code: code),
        retry_key: SecureRandom.uuid, channel_access_token: user.line_channel_access_token
      )
    else
      UserMailer.tablet_login_code(user, code).deliver_now
    end
  end
end
