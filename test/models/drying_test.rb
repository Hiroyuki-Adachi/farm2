# == Schema Information
#
# Table name: dryings(乾燥)
#
#  id                       :bigint           not null, primary key
#  carried_on(搬入日)       :date             not null
#  copy_flag(複写フラグ)    :integer          default(0), not null
#  fixed_amount(確定額)     :decimal(7, )
#  shipped_on(出荷日)       :date
#  term(年度(期))           :integer          not null
#  water_content(水分)      :decimal(3, 1)
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  drying_type_id(乾燥種別) :integer          default("unset"), not null
#  home_id(担当世帯)        :integer          default(0), not null
#  work_type_id(作業分類)   :integer
#
# Indexes
#
#  dryings_secondary  (carried_on,home_id,copy_flag) UNIQUE
#

require 'test_helper'

class DryingTest < ActiveSupport::TestCase
  setup do
    @drying1 = dryings(:drying1)
    @system2015 = systems(:s2015)
  end

  test "乾燥調整価格" do
    drying2 = dryings(:drying2)
    adjustment1 = adjustments(:adjustment1)
    moth1 = drying_moths(:drying1_moth1)
    moth2 = drying_moths(:drying1_moth2)
    rice_weight1 = moth1.rice_weight + moth2.rice_weight

    assert_equal adjustment1.rice_bag * @system2015.dry_adjust_price, drying2.amount(@system2015, drying2.home_id)
    assert_equal adjustment1.waste_weight / Drying::KG_PER_BAG_WASTE * @system2015.waste_price, drying2.waste_amount(@system2015, drying2.home_id)
    assert_equal (rice_weight1 / Drying::KG_PER_BAG_RICE).floor(1) * @system2015.dry_price, @drying1.amount(@system2015, @drying1.home_id)
  end

  # #1400 袋数(重さ/30)を小数1位で切り捨ててから単価を掛け、金額は丸めない
  test "乾燥調整価格は袋数を小数1位で切り捨ててから計算する" do
    # 1069.2 + 1201.2 = 2270.4kg => 75.68袋 => 75.6袋
    assert_equal BigDecimal("2270.4"), @drying1.harvest_weight(@system2015)

    @system2015.dry_price = 1234
    assert_equal BigDecimal("93290.4"), @drying1.amount(@system2015, @drying1.home_id)
  end

  # #1400 袋数は搬入ごとに切り捨てる。世帯別集計もその袋数を合計し、一覧の金額の合計と一致させる
  test "世帯別集計の袋数は搬入ごとに切り捨てて合計する" do
    home = homes(:home5)
    dryings = create_country_dryings(home, [31.5, 31.5])
    @system2015.dry_price = 1000

    bags = Drying.calc_total(dryings, home, @system2015)[3]

    # 31.5kg / 30 = 1.05袋 => 1.0袋 が2件。合計重量(63kg => 2.1袋)からは切り捨てない
    assert_equal BigDecimal("2.0"), bags[:country]
    assert_equal(BigDecimal("2000"), dryings.sum { |drying| drying.amount(@system2015, home.id) })
    assert_equal(dryings.sum { |drying| drying.amount(@system2015, home.id) }, bags[:country] * @system2015.dry_price)
  end

  test "乾燥調整集計" do
    home = Home.find(@drying1.home_id)
    totals = Drying.calc_total(Drying.by_home(@drying1.term, home), home, @system2015)

    assert_equal @drying1.drying_moths.sum(:rice_weight), totals[0][:country]
  end

  # #1351 搬入日は世帯の組織と年度(term)の System の期首〜期末に入っていること
  test "搬入日が期内なら作成できる" do
    assert Drying.new(term: 2015, carried_on: Date.new(2015, 12, 31), home: homes(:home5)).valid?
  end

  test "搬入日が期外なら作成できない" do
    drying = Drying.new(term: 2015, carried_on: Date.new(2016, 1, 1), home: homes(:home5))

    assert_not drying.valid?
    assert_includes drying.errors[:carried_on], "は2015年度の期間内(2015/01/01〜2015/12/31)の日付を入力してください"
  end

  test "搬入日は世帯の組織の年度で検証する" do
    # 組織2には2014年度がない(組織1にはある)
    drying = Drying.new(term: 2014, carried_on: Date.new(2014, 9, 1), home: homes(:home_other_org))

    assert_not drying.valid?
    assert_includes drying.errors[:carried_on], "は2014年度の期間内(年度が未登録)の日付を入力してください"
  end

  test "期外の既存の乾燥でも搬入日・年度・世帯を変えない更新はできる" do
    drying = Drying.new(term: 2015, carried_on: Date.new(2016, 1, 2), home: homes(:home5))
    drying.save!(validate: false)

    assert drying.update(water_content: 15.0)
  end

  private

  def create_country_dryings(home, weights)
    weights.each_with_index.map do |weight, index|
      drying = Drying.create!(term: 2015, carried_on: Date.new(2015, 9, 1 + index), home: home,
                              work_type_id: dryings(:drying1).work_type_id, drying_type_id: :country)
      DryingMoth.create!(drying: drying, moth_count: 1, moth_no: index + 1, water_content: 14.5,
                         moth_weight: 40, rice_weight: weight)
      drying
    end
  end
end
