require "test_helper"

class Users::LineHooksControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  CHANNEL_SECRET = "test_channel_secret".freeze

  setup do
    @line_user_id = 'U1234567890abcdef'
    @reply_token = 'dummy_reply_token'
    organizations(:org).update!(line_channel_secret: CHANNEL_SECRET)
  end

  test 'textメッセージイベントを受け取ったら LineHookJob を登録する' do
    assert_enqueued_with(job: LineHookJob, args: ['token=abcdefg', @line_user_id, @reply_token]) do
      post users_line_hooks_path, params: payload, as: :json
    end
    assert_response :success
  end

  test 'text以外のメッセージは LineHookJob を登録しない' do
    assert_no_enqueued_jobs(only: LineHookJob) do
      post users_line_hooks_path, params: payload(message: { type: 'image' }), as: :json
    end
    assert_response :success
  end

  test 'user以外のソースは LineHookJob を登録しない' do
    assert_no_enqueued_jobs(only: LineHookJob) do
      post users_line_hooks_path, params: payload(source: { userId: @line_user_id, type: 'group' }), as: :json
    end
    assert_response :success
  end

  test 'message以外のイベントは LineHookJob を登録しない' do
    body = { events: [{ type: 'follow', source: { userId: @line_user_id, type: 'user' }, replyToken: @reply_token }] }

    assert_no_enqueued_jobs(only: LineHookJob) do
      post users_line_hooks_path, params: body, as: :json
    end
    assert_response :success
  end

  test '先頭が対象外のイベントでも、後ろのtextメッセージを処理する' do
    body = { events: [{ type: 'follow', source: { userId: @line_user_id, type: 'user' } }] + payload[:events] }

    assert_enqueued_jobs(1, only: LineHookJob) do
      post users_line_hooks_path, params: body, as: :json
    end
    assert_response :success
  end

  test '正しい署名が付いていれば受け付ける' do
    body = payload(message: { type: 'text', text: '田植えのニュース' }).to_json

    assert_enqueued_with(job: LineHookJob, args: ['田植えのニュース', @line_user_id, @reply_token]) do
      post_signed(body, sign(body))
    end
    assert_response :success
  end

  test '検証ボタンの空のイベントにも、署名が正しければ200を返す' do
    body = '{"destination":"U8e742f61d673b39c7fff3cecb7536ef0","events":[]}'

    post_signed(body, sign(body))
    assert_response :success
  end

  test '署名が不正なら400を返し、処理しない' do
    assert_no_enqueued_jobs(only: LineHookJob) do
      post_signed(payload.to_json, sign('{"events":[]}'))
    end
    assert_response :bad_request
  end

  private

  # LineHookJob は専用のアダプタを持つため、テスト用のアダプタを明示して置き換える
  def queue_adapter_for_test
    ActiveJob::QueueAdapters::TestAdapter.new
  end

  def payload(message: { type: 'text', text: 'token=abcdefg' }, source: { userId: @line_user_id, type: 'user' })
    { events: [{ type: 'message', message: message, source: source, replyToken: @reply_token }] }
  end

  def sign(body)
    Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', CHANNEL_SECRET, body))
  end

  def post_signed(body, signature)
    post users_line_hooks_path, params: body,
                                headers: { 'Content-Type' => 'application/json', 'X-Line-Signature' => signature }
  end
end
