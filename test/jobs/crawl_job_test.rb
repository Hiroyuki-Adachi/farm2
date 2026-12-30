require "test_helper"

class CrawlJobTest < ActiveJob::TestCase
  test "perform_now モードで各ジョブが perform_now される" do
    CrawlJob.ordered_classes.each do |job_class|
      job_class.expects(:perform_now)
    end

    UserWord.expects(:match_all_topics!)
    Topic.expects(:old).with(CrawlJob::START_DAY).returns(Topic.none)

    CrawlJob.new.perform(perform_now: true)
  end

  test "perform_later モードで各ジョブが perform_later される" do
    CrawlJob.ordered_classes.each do |job_class|
      job_class.expects(:perform_later)
    end

    UserWord.expects(:match_all_topics!)
    Topic.expects(:old).with(CrawlJob::START_DAY).returns(Topic.none)

    CrawlJob.new.perform(perform_now: false)
  end

  test "古いトピックが削除される" do
    old_topics = mock("topics")
    old_topics.expects(:destroy_all)

    Topic.expects(:old).with(CrawlJob::START_DAY).returns(old_topics)
    CrawlJob.ordered_classes.each { |j| j.stubs(:perform_later) }
    UserWord.stubs(:match_all_topics!)

    CrawlJob.new.perform
  end

  test "perform_now モードで1ジョブが失敗しても次ジョブを継続し最後にエラーにする" do
    failing_job = mock("failing_job")
    next_job = mock("next_job")

    CrawlJob.stubs(:ordered_classes).returns([failing_job, next_job])
    failing_job.expects(:perform_now).raises(StandardError.new("boom"))
    next_job.expects(:perform_now)

    UserWord.expects(:match_all_topics!).never
    Topic.expects(:old).with(CrawlJob::START_DAY).returns(Topic.none)
    Rails.logger.expects(:error).with(regexp_matches(/\[CrawlJob\].*failed:/))

    error = assert_raises(StandardError) do
      CrawlJob.new.perform(perform_now: true)
    end
    assert_match("One or more crawlers failed:", error.message)
  end

  test "perform_later モードで1ジョブが失敗しても次ジョブを継続し最後にエラーにする" do
    failing_job = mock("failing_job")
    next_job = mock("next_job")

    CrawlJob.stubs(:ordered_classes).returns([failing_job, next_job])
    failing_job.expects(:perform_later).raises(StandardError.new("boom"))
    next_job.expects(:perform_later)

    UserWord.expects(:match_all_topics!).never
    Topic.expects(:old).with(CrawlJob::START_DAY).returns(Topic.none)
    Rails.logger.expects(:error).with(regexp_matches(/\[CrawlJob\].*failed:/))

    error = assert_raises(StandardError) do
      CrawlJob.new.perform(perform_now: false)
    end
    assert_match("One or more crawlers failed:", error.message)
  end

  # #1443
  test "ニュース機能を使う組織がなければ何もしない" do
    Organization.find_each { |organization| organization.update!(news_enabled: false) }
    CrawlJob.ordered_classes.each do |job_class|
      job_class.expects(:perform_now).never
      job_class.expects(:perform_later).never
    end
    Topic.expects(:old).never
    UserWord.expects(:match_all_topics!).never

    CrawlJob.perform_now(perform_now: true)
    CrawlJob.perform_now(perform_now: false)
  end

  test "登録済みのクローラーも、実行時にニュース機能が無効なら外部サイトへアクセスしない" do
    CrawlJob.ordered_classes.each(&:perform_later)
    Organization.find_each { |organization| organization.update!(news_enabled: false) }
    Mechanize.any_instance.expects(:get).never

    assert_performed_jobs(CrawlJob.ordered_classes.size) { perform_enqueued_jobs }
  end
end
