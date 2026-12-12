require "test_helper"

class PrintJobDecoratorTest < Draper::TestCase
  # #1405 一覧ではエラー内容を省略して表示する
  test "長いエラー内容は省略する" do
    message = "テストモードのため印刷していません: lp -d Canon_LBP244_Direct -n 1 -o media=iso_a4_210x297mm /var/lib/job.pdf"
    decorator = PrintJob.new(error_message: message).decorate

    assert decorator.error_truncated?
    assert_equal PrintJobDecorator::ERROR_SUMMARY_LENGTH, decorator.error_summary.length
    assert decorator.error_summary.end_with?("...")
  end

  test "短いエラー内容は省略しない" do
    decorator = PrintJob.new(error_message: "用紙切れ").decorate

    assert_not decorator.error_truncated?
    assert_equal "用紙切れ", decorator.error_summary
  end

  test "エラー内容が無ければ空" do
    decorator = PrintJob.new(error_message: nil).decorate

    assert_not decorator.error_truncated?
    assert_equal "", decorator.error_summary
  end
end
