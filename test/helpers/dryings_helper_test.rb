require "test_helper"

class DryingsHelperTest < ActionView::TestCase
  include DryingsHelper

  # #1400 袋数(重さ/30)を小数1位で切り捨ててから単価を掛け、金額は丸めない
  test "乾燥調整費は袋数を小数1位で切り捨て、金額は丸めない" do
    # 2270.4kg => 75.68袋 => 75.6袋
    assert_equal BigDecimal("93290.4"), calc_amount(BigDecimal("2270.4"), 1234)
  end

  test "Floatの重さでもBigDecimalで計算する" do
    amount = calc_amount(2270.4, 1234)

    assert_kind_of BigDecimal, amount
    assert_equal BigDecimal("93290.4"), amount
  end

  test "重さが無ければ0円" do
    assert_equal 0, calc_amount(nil, 1234)
  end

  test "くず米は袋数を小数1位で切り捨て、100円単位で四捨五入する(変更なし)" do
    # 1000kg / 25 = 40.0袋 * 1234 = 49360 => 49400
    assert_equal 49_400, calc_waste_amount(BigDecimal("1000"), 1234)
  end
end
