require 'test_helper'

class WorkKindsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:users1)
    login_as(@user)
    @work_kind = work_kinds(:work_kind_shirokaki)
    @update = { name: "試験", phonetic: 'しけん', display_order: 99, price: 1500, land_flag: true, aggregation_flag: true }
  end

  test "作業種別編集はログイン組織の既定単価を表示する" do
    systems(:s2015_org2).update!(default_price: 2300)
    @user.update!(organization: organizations(:org2))
    org2_work_kind = WorkKind.create!(organization: organizations(:org2), name: "別組織", phonetic: "べつそしき",
                                      display_order: 999, cost_type: cost_types(:cost_types1))

    get edit_work_kind_path(org2_work_kind)

    assert_response :success
    assert_select "input[name='work_kind[price]'][value='2300']"
  end

  test "作業種別マスタ一覧" do
    get work_kinds_path
    assert_response :success
  end

  test "作業種別マスタ一覧(検証者以外)" do
    login_as(users(:user_user))
    get work_kinds_path
    assert_response :error
  end

  test "作業種別マスタ新規作成(表示)" do
    get new_work_kind_path
    assert_response :success
  end

  test "作業種別マスタ新規作成はログイン組織の既定単価を表示する" do
    systems(:s2015_org2).update!(default_price: 2300)
    @user.update!(organization: organizations(:org2))

    get new_work_kind_path

    assert_response :success
    assert_select "input[name='work_kind[price]'][value='2300']"
  end

  test "作業種別マスタ新規作成(実行)" do
    assert_difference('WorkKind.kept.count') do
      assert_difference('WorkKindPrice.count') do
        post work_kinds_path, params: { work_kind: @update }
      end
    end
    assert_redirected_to work_kinds_path

    work_kind = WorkKind.last
    assert_equal @update[:name], work_kind.name
    assert_equal @user.organization_id, work_kind.organization_id
    assert_equal @update[:phonetic], work_kind.phonetic
    assert_equal @update[:display_order], work_kind.display_order
    assert_equal @update[:land_flag], work_kind.land_flag
    assert_equal @update[:aggregation_flag], work_kind.aggregation_flag

    work_kind_price = WorkKindPrice.last
    assert_equal @user.term, work_kind_price.term
    assert_equal work_kind.id, work_kind_price.work_kind_id
    assert_equal @update[:price], work_kind_price.price
  end

  test "作業種別マスタ変更(表示)" do
    get edit_work_kind_path(@work_kind)
    assert_response :success
    assert_select "#work_kind_land_flag", count: 1
    assert_select "#work_kind_aggregation_flag", count: 1
  end

  test "作業種別マスタ変更(実行)" do
    WorkKindPrice.where(work_kind_id: @work_kind).update_all(price: 1000)

    assert_no_difference('WorkKind.kept.count') do
      patch work_kind_path(@work_kind), params: { work_kind: @update }
    end
    assert_redirected_to work_kinds_path

    @work_kind.reload
    assert_equal @update[:name], @work_kind.name
    assert_equal @update[:phonetic], @work_kind.phonetic
    assert_equal @update[:display_order], @work_kind.display_order
    assert_equal @update[:land_flag], @work_kind.land_flag
    assert_equal @update[:aggregation_flag], @work_kind.aggregation_flag

    work_kind_price = WorkKindPrice.find_by(term: @user.term, work_kind_id: @work_kind)
    assert_equal @update[:price], work_kind_price.price

    WorkKindPrice.where(work_kind_id: @work_kind).where.not(term: @user.term).each do |org_work_kind_price|
      assert_equal 1000, org_work_kind_price.price
    end
  end

  test "作業種別マスタ変更で集計対象を解除できる" do
    @work_kind.update!(land_flag: true, aggregation_flag: true)

    patch work_kind_path(@work_kind), params: {
      work_kind: @update.merge(aggregation_flag: "false")
    }

    assert_redirected_to work_kinds_path
    assert_not @work_kind.reload.aggregation_flag
  end

  test "作業種別マスタ変更で土地利用を解除できる" do
    @work_kind.update!(land_flag: true, aggregation_flag: true)

    patch work_kind_path(@work_kind), params: {
      work_kind: @update.merge(land_flag: "false")
    }

    assert_redirected_to work_kinds_path
    assert_not @work_kind.reload.land_flag
    assert_not @work_kind.aggregation_flag
  end

  test "作業種別マスタ変更で土地利用が未送信でも解除できる" do
    @work_kind.update!(land_flag: true, aggregation_flag: true)

    patch work_kind_path(@work_kind), params: {
      work_kind: @update.except(:land_flag)
    }

    assert_redirected_to work_kinds_path
    assert_not @work_kind.reload.land_flag
    assert_not @work_kind.aggregation_flag
  end

  test "作業種別マスタ変更で集計対象が未送信でも解除できる" do
    @work_kind.update!(land_flag: true, aggregation_flag: true)

    patch work_kind_path(@work_kind), params: {
      work_kind: @update.except(:aggregation_flag)
    }

    assert_redirected_to work_kinds_path
    assert_not @work_kind.reload.aggregation_flag
  end

  test "作業種別マスタ変更で他組織のカテゴリは選べない" do
    other_category = work_categories(:category_rice_org2)

    assert_no_changes -> { [@work_kind.reload.name, @work_kind.categories.to_a] } do
      patch work_kind_path(@work_kind), params: { work_kind: @update, work_categories: [other_category.id] }
    end
    assert_response :not_found
  end

  test "作業種別マスタ変更(実行)(元のページへ戻る)" do
    WorkKindPrice.where(work_kind_id: @work_kind).update_all(price: 1000)

    assert_no_difference('WorkKind.kept.count') do
      patch work_kind_path(@work_kind), params: { work_kind: @update, return_to: work_kinds_path(page: 2) }
    end
    assert_redirected_to work_kinds_path(page: 2)
  end

  test "作業種別マスタ削除" do
    assert_difference('WorkKind.kept.count', -1) do
      delete work_kind_path(@work_kind)
    end
    assert_redirected_to work_kinds_path

    assert_nil WorkKind.kept.find_by(id: @work_kind.id)
  end
end
