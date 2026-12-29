# LINE Webhookで受けたテキストメッセージを処理して返信する(#1246)。
# LINEへの応答を待たせないよう、Webhookの受信とは別に実行する。
class LineHookJob < ApplicationJob
  queue_as :default

  # 引数に利用者のトークン(token=...)が含まれるため、ログに出さない
  self.log_arguments = false

  def perform(message_text, line_id, reply_token)
    LineHookService.new(message_text, line_id).call(reply_token)
  end
end
