require "test_helper"

# #1380 農作業以外の予定は、予定の組織の「その他」作業種別にする
class ScheduleOtherWorkKindTest < ActiveSupport::TestCase
  test "農作業以外の予定は予定の組織の「その他」作業種別にする" do
    organization = organizations(:org2)
    category = WorkCategory.create!(organization: organization, name: "別組織区分", display_order: 1)
    genre = WorkGenre.create!(category: category, name: "別組織種類", display_order: 1)
    other_work_type = WorkType.create!(genre: genre, name: "別組織その他", display_order: 1, other_flag: true)
    other_work_kind = WorkKind.create!(organization: organization, name: "別組織その他", phonetic: "そのた",
                                       display_order: 999, other_flag: true, cost_type: cost_types(:cost_types1))

    schedule = Schedule.create!(
      organization: organization, term: 2015, worked_at: Date.new(2015, 5, 1),
      work_type: other_work_type, work_kind: work_kinds(:work_kinds2), name: "別組織の会議", farming_flag: false,
      created_by: workers(:worker_other_org).id
    )

    assert_equal other_work_kind, schedule.work_kind
    assert_not_equal work_kinds(:work_kinds38).organization_id, schedule.work_kind.organization_id
  end
end
