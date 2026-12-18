module DryingsHelper
  def format_weight(weight)
    weight.to_fs(:delimited)
  end

  def format_bag(weight)
    format("%.1f", ((weight || 0) / Drying::KG_PER_BAG_RICE).floor(1))
  end

  def format_waste_bag(weight)
    format("%.1f", ((weight || 0) / Drying::KG_PER_BAG_WASTE).floor(1))
  end

  def format_rice_percentage(rice_weight, waste_weight)
    return "" if ((rice_weight || 0) + (waste_weight || 0)).zero?

    format("%.2f", (waste_weight || 0) / ((rice_weight || 0) + (waste_weight || 0)) * 100)
  end

  # 袋数は搬入ごとに切り捨てて合計したもの(Drying.calc_total)を受け取る。金額は丸めない(#1400)
  def calc_amount(bags, price)
    (bags || 0).to_d * price
  end

  def calc_waste_amount(weight, price)
    (((weight || 0).to_d / Drying::KG_PER_BAG_WASTE).floor(1) * price).round(-2)
  end

  def format_amount(bags, price)
    number_to_currency(calc_amount(bags, price), { precision: 0, unit: "" })
  end

  def format_bags(bags)
    format("%.1f", bags || 0)
  end

  def format_waste_amount(weight, price)
    number_to_currency(calc_waste_amount(weight, price), { precision: 0, unit: "" })
  end

  def format_area(area)
    area ? format("%.1f", area) : ""
  end

  def format_rolls(rolls)
    format("%.1f", rolls)
  end
end
