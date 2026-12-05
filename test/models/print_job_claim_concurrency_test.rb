require "test_helper"

# 印刷指示の確保(#1364)が、別トランザクションの取消・確保と競合する場合のテスト。
# 別接続でコミット前の状態を作るため、トランザクションテストを使わない。
class PrintJobClaimConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  THREAD_TIMEOUT = 10
  # ロック待ちをしないことの確認に使う上限(秒)
  NO_WAIT_LIMIT = 2

  setup do
    @organization = Organization.find(1)
    @pdf = file_fixture("print_template.pdf").binread
    @template = PrintTemplate.create!(organization_id: 1, title: "確保競合試験用", pdf_data: @pdf)
    assert_not PrintJob.where(organization_id: 1).status_waiting.exists?, "組織1に待機中の印刷指示が残っている"
    @first = create_job
    @second = create_job
  end

  teardown do
    PrintJob.where(print_template_id: @template.id).delete_all
    @template.delete
  end

  test "別トランザクションがロックしている指示は待たずに飛ばし、次の指示を確保する" do
    finish = Queue.new
    holder = hold_transaction(finish) { PrintJob.lock.find(@first.id) }

    claimer = in_thread { PrintJob.claim_next!(@organization) }
    claimed = claimer.join(NO_WAIT_LIMIT)&.value
    finish << true
    holder.join(THREAD_TIMEOUT)

    assert claimed, "ロック中の指示を待ってしまう"
    assert_equal @second.id, claimed.id
    assert_predicate @first.reload, :status_waiting?
  end

  test "同時に確保しても同じ指示を2回確保しない" do
    finish = Queue.new
    holder = hold_transaction(finish) { PrintJob.claim_next!(@organization) }

    claimer = in_thread { PrintJob.claim_next!(@organization) }
    claimed = claimer.join(NO_WAIT_LIMIT)&.value
    finish << true
    first_claimed = holder.join(THREAD_TIMEOUT).value

    assert_equal @first.id, first_claimed.id
    assert_equal @second.id, claimed&.id
  end

  test "確保中の指示の取消は確保のコミットを待ち、取り消さない" do
    finish = Queue.new
    holder = hold_transaction(finish) { PrintJob.claim_next!(@organization) }

    canceler = in_thread { PrintJob.find(@first.id).cancel! }
    assert_nil canceler.join(0.5), "確保のコミット前に取消が終わってしまう"
    finish << true
    holder.join(THREAD_TIMEOUT)

    assert_not canceler.join(THREAD_TIMEOUT).value
    assert_predicate @first.reload, :status_claimed?
  end

  private

  def create_job
    PrintJob.create!(organization_id: 1, print_template_id: @template.id, requested_by_id: 1, copies: 1)
  end

  # 別接続でブロックを実行する
  def in_thread(&)
    Thread.new { ActiveRecord::Base.connection_pool.with_connection(&) }
  end

  # 別接続のトランザクション内でブロックを実行し、finish に値が入るまでコミットしない
  def hold_transaction(finish)
    started = Queue.new
    thread = in_thread do
      ActiveRecord::Base.transaction do
        result = yield
        started << true
        finish.pop
        result
      end
    end
    started.pop
    thread
  end
end
