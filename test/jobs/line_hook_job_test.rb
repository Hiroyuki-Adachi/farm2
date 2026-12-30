require "test_helper"

class LineHookJobTest < ActiveJob::TestCase
  test "LineHookServiceで処理し、返信トークンを渡す" do
    service = mock
    service.expects(:call).with("dummy_reply_token").returns(true)
    LineHookService.expects(:new).with("token=abcdefg", "U1234567890abcdef").returns(service)

    LineHookJob.perform_now("token=abcdefg", "U1234567890abcdef", "dummy_reply_token")
  end

  test "引数をログに出さない" do
    assert_not LineHookJob.log_arguments
  end

  test "返信期限があるため、他のジョブと同じ待ち行列に入れずWebアプリ内で実行する" do
    assert_instance_of ActiveJob::QueueAdapters::AsyncAdapter, LineHookJob.queue_adapter
    assert_not_same ApplicationJob.queue_adapter, LineHookJob.queue_adapter
  end

  test "DB接続数は、Pumaと返信用のスレッドの合計以上ある" do
    puma_threads = ENV.fetch("RAILS_MAX_THREADS", 3).to_i

    assert_operator puma_threads + LineHookJob::MAX_THREADS, :<=, ActiveRecord::Base.connection_pool.size
  end
end
