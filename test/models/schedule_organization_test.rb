require "test_helper"

class ScheduleOrganizationTest < ActiveSupport::TestCase
  setup do
    @organization = organizations(:org2)
    @attributes = {
      organization: @organization, term: 2015, worked_at: Date.new(2015, 5, 1),
      work_type: work_types(:work_type_org2), work_kind: work_kinds(:work_kinds2), name: "別組織の予定"
    }
  end

  test "作成者を指定しなくても指定した組織を保持する" do
    schedule = Schedule.new(@attributes)

    assert_equal 0, schedule.created_by
    schedule.save!

    assert_equal @organization, schedule.reload.organization
  end

  test "作成者が存在しなくても指定した組織を保持する" do
    schedule = Schedule.create!(@attributes.merge(created_by: -1))

    assert_equal @organization, schedule.reload.organization
  end

  test "作成者の組織より明示的に指定した組織を優先する" do
    schedule = Schedule.create!(@attributes.merge(created_by: workers(:worker1).id))

    assert_equal @organization, schedule.reload.organization
  end

  test "組織を指定しなければDBの初期値より作成者の組織を優先する" do
    schedule = Schedule.create!(@attributes.except(:organization).merge(created_by: workers(:worker_other_org).id))

    assert_equal @organization, schedule.reload.organization
  end

  test "組織が空なら作成者の組織を補う" do
    schedule = Schedule.create!(@attributes.merge(organization: nil, created_by: workers(:worker_other_org).id))

    assert_equal @organization, schedule.reload.organization
  end

  test "組織も作成者もなければ先頭の組織を補う" do
    schedule = Schedule.new(@attributes.merge(organization: nil, work_type: work_types(:work_types23)))
    schedule.save!

    assert_equal Organization.order(:id).first, schedule.reload.organization
  end

  test "作成者を変更しても保存済みの組織を保持する" do
    schedule = Schedule.create!(@attributes.merge(created_by: workers(:worker_other_org).id))
    schedule.update!(created_by: workers(:worker1).id)

    assert_equal @organization, schedule.reload.organization
  end
end
