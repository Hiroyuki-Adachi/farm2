class Users::LineHooksController < ApplicationController
  protect_from_forgery with: :null_session
  skip_before_action :authenticate_user!
  before_action :verify_line_signature

  def create
    events = params['events'] || []
    events.each do |event|
      next unless event['type'] == 'message' && event['message']['type'] == 'text'
      next unless event['source']['type'] == 'user'

      LineHookJob.perform_later(event['message']['text'], event['source']['userId'], event['replyToken'])
    end
    head :ok
  end

  private

  # #1246 署名があるときだけ検証する。
  # GASの中継はヘッダーを引き継げず署名が付かないため、Webhook URLをこのアプリへ切り替えるまでは署名なしも受け付ける。
  def verify_line_signature
    signature = request.headers['X-Line-Signature']
    return if signature.blank?
    return if LineSignatureVerifier.valid?(request.raw_post, signature)

    logger.error "[LINE] invalid webhook signature from #{request.remote_ip}"
    head :bad_request
  end
end
