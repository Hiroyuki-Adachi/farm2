require "test_helper"
require "csv"

# #1381 日報・予定・カレンダー・土地集計で選べる作業種別は自組織のものに限る
class WorkKindSelectionScopeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:users1)
    login_as(@user)
    @own = work_kinds(:work_kind_shirokaki)
    @other = WorkKind.create!(organization: organizations(:org2), name: "別組織作業種別", phonetic: "べつそしき",
                              display_order: 999, land_flag: true, cost_type: cost_types(:cost_types1))
  end

  test "日報の一覧と作業種別の切り替えに他組織の作業種別を表示しない" do
    get works_path
    assert_response :success
    assert_select "select#work_kind_id option", text: @own.name
    assert_select "select#work_kind_id option", text: @other.name, count: 0

    get work_kinds_works_path(format: :turbo_stream)
    assert_response :success
    assert_includes response.body, @own.name
    assert_not_includes response.body, @other.name

    get work_kinds_works_path(format: :turbo_stream), params: { work_type_id: work_types(:work_types23).id }
    assert_response :success
    assert_includes response.body, @own.name
  end

  test "日報に他組織の作業種別は登録・更新できない" do
    attributes = { worked_at: "2015-05-05", weather_id: :sunny, start_at: "08:00", end_at: "17:00",
                   work_type_id: work_types(:work_types23).id, work_kind_id: @other.id, name: "", remarks: "" }
    assert_no_difference("Work.count") { post works_path, params: { work: attributes } }
    assert_response :service_unavailable

    work = works(:works1)
    assert_no_changes -> { work.reload.work_kind_id } do
      patch work_path(work), params: { regist: true, work: attributes }
    end
    assert_response :service_unavailable
  end

  test "予定に他組織の作業種別は登録・更新できない" do
    attributes = { worked_at: "2015-05-06", work_type_id: work_types(:work_types23).id, work_kind_id: @other.id,
                   start_at: "08:00", end_at: "17:00", calendar_remove_flag: false, farming_flag: true,
                   line_flag: false, minutes_flag: false, name: "テスト" }
    assert_no_difference("Schedule.count") { post schedules_path, params: { schedule: attributes } }
    assert_response :service_unavailable

    schedule = schedules(:schedule1)
    assert_no_changes -> { schedule.reload.work_kind_id } do
      patch schedule_path(schedule), params: { schedule: attributes }
    end
    assert_response :service_unavailable
  end

  test "「その他」の作業種別がない組織では、農作業以外の予定は入力エラーにする" do
    work_kinds(:work_kinds38).update!(other_flag: false)

    assert_no_difference("Schedule.count") do
      post schedules_path, params: {
        schedule: { worked_at: "2015-05-06", work_type_id: work_types(:work_types23).id, work_kind_id: @own.id,
                    start_at: "08:00", end_at: "17:00", calendar_remove_flag: false, farming_flag: false,
                    line_flag: false, minutes_flag: false, name: "会議" }
      }
    end
    assert_response :unprocessable_content
    assert_includes response.body, "「その他」の作業種別が登録されていない"
  end

  test "トラックの作業種別に他組織の作業種別を表示しない" do
    truck_type = machine_types(:machine_types_removable)
    organizations(:org).update!(truck_id: truck_type.id)
    truck_type.work_kinds = [@own, @other]

    get works_trucks_path
    assert_response :success
    assert_select "#truck-work-kind-tabs a", text: @own.name
    assert_select "#truck-work-kind-tabs a", text: @other.name, count: 0
  end

  test "土地の集計に他組織の作業種別を表示せず、IDを指定しても集計しない" do
    @own.update!(land_flag: true)

    get lands_totals_path
    assert_response :success
    assert_select "select option", text: @own.name
    assert_select "select option", text: @other.name, count: 0

    get lands_totals_path, params: { work_kinds: [@other.id] }
    assert_response :not_found

    get lands_totals_path(format: :csv), params: { work_kinds: [@own.id, @other.id] }
    assert_response :not_found
  end

  test "土地の集計の見出しは選んだ順に作業種別を並べる" do
    ids = [work_kinds(:work_kind_shirokaki), work_kinds(:work_kind_taue)]

    get lands_totals_path(format: :csv), params: { work_kinds: ids.map(&:id) }
    assert_response :success
    header = CSV.parse(response.body.dup.force_encoding(Encoding::Windows_31J).encode(Encoding::UTF_8)).first
    assert_equal ids.map(&:name), header.last(2)
  end

  test "カレンダーとExcel出力に他組織の作業種別を含めない" do
    CalendarWorkKind.where(user: @user).destroy_all
    CalendarWorkKind.create!(user: @user, work_kind: @other, text_color: "#000000")
    CalendarWorkKind.create!(user: @user, work_kind: @own, text_color: "#000000")

    get calendars_path
    assert_response :success
    # 画面には作業種別ごとの文字色のスタイルを出力する
    assert_match(/\D#{@own.id}\s*\{/, response.body)
    assert_no_match(/\D#{@other.id}\s*\{/, response.body)

    %w[3 6].each do |months|
      get calendars_excels_path(months: months)
      assert_response :success
      title = RubyXL::Parser.parse_buffer(response.body)[0].sheet_data.rows.compact.flat_map { |row| row.cells.compact.map { |cell| cell.value.to_s } }
      assert(title.any? { |value| value.include?(@own.name) })
      assert(title.none? { |value| value.include?(@other.name) })
    end
  end
end
