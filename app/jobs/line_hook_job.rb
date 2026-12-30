# LINE Webhookで受けたテキストメッセージを処理して返信する(#1246)。
# LINEへの応答を待たせないよう、Webhookの受信とは別に実行する。
class LineHookJob < ApplicationJob
  queue_as :default

  # 返信トークンは受信から1分以内に使う必要があるため、時間のかかるジョブと並ぶ delayed_job には入れず、
  # Webアプリ(Puma)内のスレッドで実行する。再起動で未実行の返信は失われるが、期限があるので後から実行する意味もない。
  # スレッド数は、Pumaのスレッドと合わせてDB接続数(database.ymlのpool)を超えないようにする。
  MAX_THREADS = 2
  self.queue_adapter = ActiveJob::QueueAdapters::AsyncAdapter.new(max_threads: MAX_THREADS)

  # 引数に利用者のトークン(token=...)が含まれるため、ログに出さない
  self.log_arguments = false

  def perform(message_text, line_id, reply_token)
    LineHookService.new(message_text, line_id).call(reply_token)
  end
end
