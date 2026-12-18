# #1401 スマホの日報一覧の表示期間
#
# 直近の確定日(fixes.fixed_at)を締めとし、
# - 締めた期間(前回の確定日の翌日〜直近の確定日)は、確定日の翌月末まで表示する
# - 締めていない期間(直近の確定日の翌日〜)は常に表示する
# 確定が一度もなければ、今日を含む年度の期首から表示する。
class PersonalWorkPeriod
  attr_reader :closed_from, :closed_to, :open_from

  def initialize(organization_id, today = Time.zone.today)
    latest, previous = Fix.for_organization(organization_id)
      .where(fixed_at: ..today)
      .distinct
      .order(fixed_at: :desc)
      .limit(2)
      .pluck(:fixed_at)

    if latest.nil?
      @open_from = term_start(organization_id, today)
      return
    end

    @open_from = latest + 1
    return if today > latest.next_month.end_of_month

    @closed_to = latest
    @closed_from = previous ? previous + 1 : term_start(organization_id, latest)
  end

  def closed?
    closed_to.present?
  end

  # 表示する期間の初日
  def display_from
    closed_from || open_from
  end

  private

  def term_start(organization_id, date)
    System.get_system(date, organization_id)&.start_date || date.beginning_of_year
  end
end
