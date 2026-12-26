require "test_helper"

# #1382 原価・集計で参照する作業種別は自組織のものに限る
class WorkKindAggregationScopeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:users1)
    login_as(@user)
    @own = work_kinds(:work_kind_taue)
    @own.update!(aggregation_flag: true, broccoli_mark: "A")
    # 名称は自組織の「田植」より後ろに並ぶもの(記号ごとの MAX(name) に混ざると表示が変わる)
    @other = WorkKind.create!(organization: organizations(:org2), name: "龍組織作業種別", phonetic: "あ",
                              display_order: 1, land_flag: true, aggregation_flag: true, broccoli_mark: "A",
                              cost_type: cost_types(:cost_types1))
  end

  test "面積の集計に他組織の作業種別を表示しない" do
    get statistics_areas_path

    assert_response :success
    assert_select "input[type=radio][name=work_kind_id][value=?]", @own.id.to_s, 1
    assert_select "input[type=radio][name=work_kind_id][value=?]", @other.id.to_s, 0
  end

  test "面積の集計で他組織の作業種別を指定しても自組織の作業種別で集計する" do
    get statistics_areas_path(format: :json), params: { work_kind_id: @other.id }

    assert_response :success
    assert_equal @own.name, response.parsed_body["title"]
  end

  test "GAP月報の記号の凡例に他組織の作業種別が混ざらない" do
    WorkKind.create!(organization: organizations(:org2), name: "別組織だけの記号", phonetic: "べつ",
                     display_order: 2, land_flag: true, broccoli_mark: "Z", cost_type: cost_types(:cost_types1))

    get gaps_monthly_reports_path

    assert_response :success
    assert_select "td", text: @own.name, count: 1
    assert_select "td", text: @other.name, count: 0
    assert_select "td", text: "別組織だけの記号", count: 0
  end

  test "原価のエラー表示は自組織の原価に使われた作業種別だけを表示する" do
    work = works(:works1)
    create_cost_without_type(@user.organization_id, work)
    other_work = work.dup
    other_work.assign_attributes(organization_id: organizations(:org2).id, work_kind_id: @other.id)
    other_work.save!(validate: false)
    create_cost_without_type(organizations(:org2).id, other_work)

    get total_costs_path

    assert_response :success
    assert_select "h1", "原価区分別原価エラー"
    assert_select "td", text: work.work_kind.name
    assert_select "td", text: @other.name, count: 0
  end

  test "作業単価は作業種別ごとに決まり、未設定なら組織の標準単価を使う" do
    term = @user.term
    systems(:s2015).update!(default_price: 1100)
    systems(:s2015_org2).update!(default_price: 2200)
    WorkKindPrice.where(work_kind_id: [@own.id, @other.id], term: term).delete_all

    assert_equal 1100, WorkKindPrice.price(@own, term, organization_id: @own.organization_id)
    assert_equal 2200, WorkKindPrice.price(@other, term, organization_id: @other.organization_id)

    WorkKindPrice.create!(work_kind: @own, term: term, price: 1500)
    WorkKindPrice.create!(work_kind: @other, term: term, price: 2500)

    assert_equal 1500, WorkKindPrice.price(@own, term, organization_id: @own.organization_id)
    assert_equal 2500, WorkKindPrice.price(@other, term, organization_id: @other.organization_id)
  end

  private

  def create_cost_without_type(organization_id, work)
    TotalCost.create!(organization_id: organization_id, term: @user.term, work: work,
                      total_cost_type_id: TotalCostType::WORKWORKER.id, occurred_on: work.worked_at, amount: 100)
  end
end
