require "test_helper"

# #1380 作業種別の保守画面・組織設定は自組織の作業種別に限る
class WorkKindOrganizationScopeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:users1)
    login_as(@user)
    @own = work_kinds(:work_kind_shirokaki)
    @other = WorkKind.create!(organization: organizations(:org2), name: "別組織作業種別", phonetic: "べつそしき",
                              display_order: 999, cost_type: cost_types(:cost_types1))
  end

  test "作業種別マスタの一覧に他組織の作業種別を表示しない" do
    get work_kinds_path
    assert_response :success
    assert_not_includes response.body, @other.name
  end

  test "他組織の作業種別は修正・削除できない" do
    get edit_work_kind_path(@other)
    assert_response :not_found

    patch work_kind_path(@other), params: { work_kind: { name: "変更", phonetic: "へんこう", display_order: 1, price: 1 } }
    assert_response :not_found
    assert_equal "別組織作業種別", @other.reload.name

    delete work_kind_path(@other)
    assert_response :not_found
    assert @other.reload.kept?
  end

  test "カレンダー作業種別に他組織の作業種別を表示せず、登録もできない" do
    get calendar_work_kinds_path
    assert_response :success
    assert_not_includes response.body, @other.name

    assert_no_difference("CalendarWorkKind.count") do
      post calendar_work_kinds_path, params: {
        calendar_term: 2015, work_kind_id: [@other.id.to_s], text_color: { @other.id.to_s => "#000000" }
      }
    end
    assert_response :not_found
  end

  test "機械種別は自組織の作業種別だけ選べて、他組織の作業種別との関連は残す" do
    machine_type = machine_types(:machine_type_test)
    machine_type.work_kinds = [@other]

    get edit_machine_type_path(machine_type)
    assert_response :success
    assert_not_includes response.body, @other.name

    patch machine_type_path(machine_type), params: {
      machine_type: { name: machine_type.name, display_order: machine_type.display_order }, work_kinds: [@own.id]
    }
    assert_redirected_to machine_types_path
    assert_equal [@own.id, @other.id].sort, machine_type.reload.work_kinds.ids.sort

    # 他組織の作業種別が含まれていれば、種別そのものも保存しない
    assert_no_changes -> { [machine_type.reload.name, machine_type.work_kinds.ids.sort] } do
      patch machine_type_path(machine_type), params: {
        machine_type: { name: "変更", display_order: machine_type.display_order }, work_kinds: [@other.id]
      }
    end
    assert_response :not_found

    assert_no_difference("MachineType.count") do
      post machine_types_path, params: { machine_type: { name: "新規", display_order: 99 }, work_kinds: [@other.id] }
    end
    assert_response :not_found
  end

  test "薬剤種別は自組織の作業種別だけ選べて、他組織の作業種別との関連は残す" do
    chemical_type = chemical_types(:chemical_type_empty)
    chemical_type.work_kinds = [@other]

    get edit_chemical_type_path(chemical_type)
    assert_response :success
    assert_not_includes response.body, @other.name

    patch chemical_type_path(chemical_type), params: {
      chemical_type: { name: chemical_type.name, display_order: chemical_type.display_order }, work_kinds: [@own.id]
    }
    assert_redirected_to chemical_types_path
    assert_equal [@own.id, @other.id].sort, chemical_type.reload.work_kinds.ids.sort

    # 他組織の作業種別が含まれていれば、種別そのものも保存しない
    assert_no_changes -> { [chemical_type.reload.name, chemical_type.work_kinds.ids.sort] } do
      patch chemical_type_path(chemical_type), params: {
        chemical_type: { name: "変更", display_order: chemical_type.display_order }, work_kinds: [@other.id]
      }
    end
    assert_response :not_found

    assert_no_difference("ChemicalType.count") do
      post chemical_types_path, params: { chemical_type: { name: "新規", display_order: 99 }, work_kinds: [@other.id] }
    end
    assert_response :not_found
  end

  test "原価種別は自組織の作業種別だけ選べて、他組織の作業種別の原価種別は変えない" do
    cost_type = cost_types(:cost_types1)
    other_cost_type = CostType.create!(name: "別の原価種別", phonetic: "べつのげんか", display_order: 99)
    @own.update!(cost_type: other_cost_type)

    get cost_types_path
    assert_response :success
    assert_not_includes response.body, @other.name

    get edit_cost_type_path(cost_type)
    assert_response :success
    assert_not_includes response.body, @other.name

    patch cost_type_path(cost_type), params: {
      cost_type: { name: cost_type.name, phonetic: cost_type.phonetic, display_order: cost_type.display_order,
                   work_kind_ids: [@own.id] }
    }
    assert_redirected_to cost_types_path
    assert_equal cost_type, @own.reload.cost_type
    assert_equal cost_type, @other.reload.cost_type

    patch cost_type_path(cost_type), params: {
      cost_type: { name: cost_type.name, phonetic: cost_type.phonetic, display_order: cost_type.display_order,
                   work_kind_ids: [@other.id] }
    }
    assert_response :not_found
  end

  test "原価種別の対応作業を全て外しても、他組織の作業種別の原価種別は変えない" do
    cost_type = cost_types(:cost_types1)
    @own.update!(cost_type: cost_type)
    @other.update!(cost_type: cost_type)

    # チェックを全て外したフォームは work_kind_ids を送信しない
    patch cost_type_path(cost_type), params: {
      cost_type: { name: cost_type.name, phonetic: cost_type.phonetic, display_order: cost_type.display_order }
    }
    assert_redirected_to cost_types_path
    assert_nil @own.reload.cost_type_id
    assert_equal cost_type, @other.reload.cost_type
  end

  test "組織設定の作業種別の選択肢に他組織の作業種別を表示せず、登録もできない" do
    organization = organizations(:org)

    get edit_organization_path(organization)
    assert_response :success
    assert_select "select#organization_rice_planting_id option", text: @own.name
    assert_select "select#organization_rice_planting_id option", text: @other.name, count: 0

    assert_no_changes -> { organization.reload.rice_planting_id } do
      patch organization_path(organization), params: { organization: { rice_planting_id: @other.id } }
    end
    assert_response :unprocessable_content
    assert_match "同じ組織の作業種別を選択してください", response.body
  end
end
