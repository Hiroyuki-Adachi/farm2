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
end
