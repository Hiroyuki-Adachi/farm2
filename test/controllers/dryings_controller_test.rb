require 'test_helper'

class DryingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    login_as(users(:users1))
  end

  # #1400 世帯別集計の金額は、搬入ごとに袋数を切り捨てた金額の合計と一致する
  test "世帯別集計の乾籾出荷は搬入ごとに切り捨てた袋数で計算する" do
    home = homes(:home5)
    [31.5, 31.5].each_with_index do |weight, index|
      drying = Drying.create!(term: 2015, carried_on: Date.new(2015, 9, 1 + index), home: home,
                              work_type_id: dryings(:drying1).work_type_id, drying_type_id: :country)
      DryingMoth.create!(drying: drying, moth_count: 1, moth_no: index + 1, water_content: 14.5,
                         moth_weight: 40, rice_weight: weight)
    end
    systems(:s2015).update!(dry_price: 1000)

    get drying_path(id: home.id)

    assert_response :success
    row = css_select("tr").find { |tr| tr.at_css("th")&.text == "乾籾出荷" && tr.css("td").size == 4 }
    assert_equal(["63.0", "2.0", "1,000", "2,000"], row.css("td").map { |td| td.text.strip })
  end

  test "乾燥一覧" do
    get dryings_path
    assert_response :success
  end

  test "乾燥一覧(管理者以外)" do
    login_as(users(:user_checker))
    get dryings_path
    assert_response :error
  end

  test "乾燥作成" do
    new_drying = {
      term: systems(:s2015).term,
      carried_on: works(:work_harvest1).worked_at,
      home_id: homes(:home5).id
    }
    assert_difference('Drying.count') do
      post dryings_path, params: { drying: new_drying }
    end
    assert_redirected_to dryings_path

    drying = Drying.last
    assert_equal new_drying[:term], drying.term
    assert_equal new_drying[:carried_on], drying.carried_on
    assert_equal new_drying[:home_id], drying.home_id
  end

  test "乾燥照会" do
    get drying_path(id: homes(:home31).id)
    assert_response :success
  end

  test "別組織の乾燥照会" do
    get drying_path(id: homes(:home_other_org).id)

    assert_response :not_found
  end

  test "乾燥編集" do
    get edit_drying_path(id: dryings(:drying1).id)
    assert_response :success
  end

  test "別組織の乾燥編集" do
    drying = Drying.create!(
      term: systems(:s2015).term,
      work_type_id: work_types(:work_type_org2).id,
      home_id: homes(:home_other_org).id,
      drying_type_id: :country,
      carried_on: Date.new(2015, 8, 31),
      shipped_on: Date.new(2015, 9, 1)
    )

    get edit_drying_path(id: drying.id)

    assert_response :not_found
  end

  test "乾燥登録(カントリー)" do
    drying = dryings(:drying2)
    new_drying = {
      term: systems(:s2015).term,
      shipped_on: drying.carried_on + 1,
      drying_type_id: :country,
      drying_moths_attributes: [
        { moth_count: 1, moth_no: 1000, water_content: 14.1, moth_weight: 760, rice_weight: 529.2 },
        { moth_count: 2, moth_no: 1001, water_content: 14.9, moth_weight: 688, rice_weight: 487.7 },
        { moth_count: 3 },
        { moth_count: 4 }
      ]
    }

    assert_difference('Adjustment.count', -1) do
      assert_difference('DryingMoth.count', 4) do
        assert_no_difference('Drying.count') do
          patch drying_path(drying.id), params: { drying: new_drying }
        end
      end
    end
    assert_redirected_to drying_path(drying.home_id)

    drying.reload
    assert_equal new_drying[:term], drying.term
    assert_equal new_drying[:shipped_on], drying.shipped_on
    assert_equal new_drying[:drying_type_id], drying.drying_type_id.to_sym

    DryingMoth.where(drying_id: drying.id).order(:moth_count).each_with_index do |dm, i|
      assert_equal new_drying[:drying_moths_attributes][i][:moth_count], dm.moth_count
      if new_drying[:drying_moths_attributes][i][:moth_no]
        assert_equal new_drying[:drying_moths_attributes][i][:moth_no], dm.moth_no
      else
        assert_nil dm.moth_no
      end
      if new_drying[:drying_moths_attributes][i][:water_content]
        assert_equal new_drying[:drying_moths_attributes][i][:water_content], dm.water_content
      else
        assert_nil dm.water_content
      end
      if new_drying[:drying_moths_attributes][i][:moth_weight]
        assert_equal new_drying[:drying_moths_attributes][i][:moth_weight], dm.moth_weight
      else
        assert_nil dm.moth_weight
      end
      if new_drying[:drying_moths_attributes][i][:rice_weight]
        assert_equal new_drying[:drying_moths_attributes][i][:rice_weight], dm.rice_weight
      else
        assert_nil dm.rice_weight
      end
    end

    assert_nil Adjustment.find_by(drying_id: drying.id)
  end

  test "乾燥登録(乾燥調整)" do
    drying = dryings(:drying1)
    new_drying = {
      term: systems(:s2015).term,
      shipped_on: drying.carried_on + 1,
      drying_type_id: :self,
      adjustment_attributes: {
        home_id: drying.home_id, rice_bag: 65, half_weight: 25, waste_weight: 120
      }
    }
    assert_difference('Adjustment.count', 1) do
      assert_difference('DryingMoth.count', -4) do
        assert_no_difference('Drying.count') do
          patch drying_path(drying.id), params: { drying: new_drying }
        end
      end
    end
    assert_redirected_to drying_path(drying.home_id)

    drying.reload
    assert_equal new_drying[:term], drying.term
    assert_equal new_drying[:shipped_on], drying.shipped_on
    assert_equal new_drying[:drying_type_id], drying.drying_type_id.to_sym

    assert_empty DryingMoth.where(drying_id: drying.id)

    adjustment = Adjustment.find_by(drying_id: drying.id)
    assert_not_nil adjustment
    assert_equal new_drying[:adjustment_attributes][:home_id], adjustment.home_id
    assert_equal new_drying[:adjustment_attributes][:rice_bag], adjustment.rice_bag
    assert_equal new_drying[:adjustment_attributes][:half_weight], adjustment.half_weight
    assert_equal new_drying[:adjustment_attributes][:waste_weight], adjustment.waste_weight
  end

  test "乾燥登録(乾燥のみ)" do
    drying = dryings(:drying1)
    new_drying = {
      term: systems(:s2015).term,
      shipped_on: drying.carried_on + 1,
      drying_type_id: :another,
      adjustment_attributes: {
        home_id: homes(:home31).id, rice_bag: 65, half_weight: 25, waste_weight: 120
      }
    }
    assert_difference('Adjustment.count', 1) do
      assert_difference('DryingMoth.count', -4) do
        assert_no_difference('Drying.count') do
          patch drying_path(drying.id), params: { drying: new_drying }
        end
      end
    end
    assert_redirected_to drying_path(drying.home_id)

    drying.reload
    assert_equal new_drying[:term], drying.term
    assert_equal new_drying[:shipped_on], drying.shipped_on
    assert_equal new_drying[:drying_type_id], drying.drying_type_id.to_sym

    assert_empty DryingMoth.where(drying_id: drying.id)

    adjustment = Adjustment.find_by(drying_id: drying.id)
    assert_not_nil adjustment
    assert_equal new_drying[:adjustment_attributes][:home_id], adjustment.home_id
    assert_equal new_drying[:adjustment_attributes][:rice_bag], adjustment.rice_bag
    assert_equal new_drying[:adjustment_attributes][:half_weight], adjustment.half_weight
    assert_equal new_drying[:adjustment_attributes][:waste_weight], adjustment.waste_weight
  end

  test "乾燥削除(乾燥調整)" do
    drying = dryings(:drying2)
    assert_difference('Adjustment.count', -1) do
      assert_difference('Drying.count', -1) do
        delete drying_path(drying.id)
      end
    end
    assert_redirected_to dryings_path

    assert_nil Drying.find_by(id: drying.id)
    assert_empty Adjustment.where(drying_id: drying.id)
  end

  test "乾燥削除(カントリー)" do
    drying = dryings(:drying1)
    assert_difference('DryingMoth.count', -4) do
      assert_difference('Drying.count', -1) do
        delete drying_path(drying.id)
      end
    end
    assert_redirected_to dryings_path

    assert_nil Drying.find_by(id: drying.id)
    assert_empty DryingMoth.where(drying_id: drying.id)
  end

  test "乾燥複写" do
    drying = dryings(:drying1)
    assert_difference('Drying.count') do
      post copy_drying_path(drying.id)
    end

    copy_drying = Drying.last
    assert_equal drying.term, copy_drying.term
    assert_equal drying.carried_on, copy_drying.carried_on
    assert_equal drying.home_id, copy_drying.home_id
  end

  test "別組織の世帯では乾燥作成できない" do
    new_drying = {
      term: systems(:s2015).term,
      carried_on: Date.new(2015, 8, 31),
      home_id: homes(:home_other_org).id
    }

    assert_no_difference('Drying.count') do
      post dryings_path, params: { drying: new_drying }
    end
    assert_response :error
  end

  # #1351 期外の搬入日を直接送っても保存せず、一覧にエラーを表示する
  test "乾燥作成(期外の搬入日は登録できない)" do
    assert_no_difference('Drying.count') do
      post dryings_path, params: { drying: { term: 2015, carried_on: "2016-01-01", home_id: homes(:home5).id } }
    end

    assert_redirected_to dryings_path
    follow_redirect!
    assert_select '#flash_messages', text: /搬入日は2015年度の期間内/
  end

  # #1351 期外の搬入日で更新しても保存せず、編集画面をエラー付きで再表示する
  test "乾燥更新(期外の搬入日は更新できない)" do
    drying = dryings(:drying1)
    carried_on = drying.carried_on

    patch drying_path(drying), params: { drying: { carried_on: "2016-01-01" } }

    assert_response :unprocessable_content
    assert_select '.alert-danger', text: /搬入日は2015年度の期間内/
    assert_equal carried_on, drying.reload.carried_on
  end
end
