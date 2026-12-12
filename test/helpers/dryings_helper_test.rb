require "test_helper"

class DryingsHelperTest < ActionView::TestCase
  include DryingsHelper

  # #1400 袋数は搬入ごとに切り捨てて合計したもの(Drying.calc_total)を受け取り、単価を掛ける。金額は丸めない
  test "乾燥調整費は袋数に単価を掛け、金額は丸めない" do
    assert_equal BigDecimal("93290.4"), calc_amount(BigDecimal("75.6"), 1234)
  end

  test "Floatの袋数でもBigDecimalで計算する" do
    amount = calc_amount(75.6, 1234)

    assert_kind_of BigDecimal, amount
    assert_equal BigDecimal("93290.4"), amount
  end

  test "袋数が無ければ0円" do
    assert_equal 0, calc_amount(nil, 1234)
  end

  test "袋数は小数1位で表示する" do
    assert_equal "2.0", format_bags(BigDecimal(2))
    assert_equal "0.0", format_bags(nil)
  end

  test "くず米は袋数を小数1位で切り捨て、100円単位で四捨五入する(変更なし)" do
    # 1000kg / 25 = 40.0袋 * 1234 = 49360 => 49400
    assert_equal 49_400, calc_waste_amount(BigDecimal("1000"), 1234)
  end
end
