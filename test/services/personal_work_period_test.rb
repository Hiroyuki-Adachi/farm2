require "test_helper"

# #1401 スマホの日報一覧は、締め(確定日)の翌月末まで締めた期間を表示する
class PersonalWorkPeriodTest < ActiveSupport::TestCase
  setup do
    @organization = organizations(:org)
    Fix.for_organization(@organization).delete_all
  end

  test "確定が無ければ年度の期首から表示し、締めた期間は表示しない" do
    period = PersonalWorkPeriod.new(@organization.id, Date.new(2015, 3, 10))

    assert_not period.closed?
    assert_equal Date.new(2015, 1, 1), period.open_from
    assert_equal Date.new(2015, 1, 1), period.display_from
  end

  test "最初の確定は年度の期首から確定日までを締めた期間にする" do
    create_fix(Date.new(2015, 6, 30))

    period = PersonalWorkPeriod.new(@organization.id, Date.new(2015, 7, 15))

    assert period.closed?
    assert_equal Date.new(2015, 1, 1), period.closed_from
    assert_equal Date.new(2015, 6, 30), period.closed_to
    assert_equal Date.new(2015, 7, 1), period.open_from
  end

  test "締めた期間は前回の確定日の翌日から、確定日の翌月末まで表示する" do
    create_fix(Date.new(2015, 6, 30))
    create_fix(Date.new(2015, 11, 30))

    period = PersonalWorkPeriod.new(@organization.id, Date.new(2015, 12, 31))

    assert period.closed?
    assert_equal Date.new(2015, 7, 1), period.closed_from
    assert_equal Date.new(2015, 11, 30), period.closed_to
    assert_equal Date.new(2015, 12, 1), period.open_from
    assert_equal Date.new(2015, 7, 1), period.display_from
  end

  test "確定日の翌々月になったら締めた期間は表示しない" do
    create_fix(Date.new(2015, 6, 30))

    period = PersonalWorkPeriod.new(@organization.id, Date.new(2015, 8, 1))

    assert_not period.closed?
    assert_equal Date.new(2015, 7, 1), period.open_from
    assert_equal Date.new(2015, 7, 1), period.display_from
  end

  test "月の途中の確定日でも翌月末まで表示する" do
    create_fix(Date.new(2015, 6, 15))

    assert PersonalWorkPeriod.new(@organization.id, Date.new(2015, 7, 31)).closed?
    assert_not PersonalWorkPeriod.new(@organization.id, Date.new(2015, 8, 1)).closed?
  end

  test "今日より後の確定日は使わない" do
    create_fix(Date.new(2015, 6, 30))
    create_fix(Date.new(2015, 11, 30))

    period = PersonalWorkPeriod.new(@organization.id, Date.new(2015, 7, 10))

    assert_equal Date.new(2015, 6, 30), period.closed_to
    assert_equal Date.new(2015, 7, 1), period.open_from
  end

  test "他の組織の確定は使わない" do
    Fix.create!(organization_id: organizations(:org2).id, term: 2015, fixed_at: Date.new(2015, 6, 30),
                works_count: 0, hours: 0, works_amount: 0, machines_amount: 0, fixed_by: workers(:worker1).id)

    assert_not PersonalWorkPeriod.new(@organization.id, Date.new(2015, 7, 10)).closed?
  end

  private

  def create_fix(fixed_at)
    Fix.create!(organization_id: @organization.id, term: fixed_at.year, fixed_at: fixed_at,
                works_count: 0, hours: 0, works_amount: 0, machines_amount: 0, fixed_by: workers(:worker1).id)
  end
end
