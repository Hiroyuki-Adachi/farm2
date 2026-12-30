# == Schema Information
#
# Table name: organizations(組織(体系)マスタ)
#
#  id(組織(体系)マスタ)                                      :integer          not null, primary key
#  account_number(口座番号)                                  :string(7)        default("0000000"), not null
#  bank_code(銀行コード)                                     :string(4)        default("0000"), not null
#  branch_code(支店コード)                                   :string(3)        default("000"), not null
#  chemical_group_count(薬剤グループ数)                      :integer          default(1)
#  chemicals_count(作業日報の薬剤数)                         :integer          default(4), not null
#  consignor_code(委託者コード)                              :string(10)
#  consignor_name(委託者コード)                              :string(40)
#  daily_worker(作業日報の作業者名付加情報)                  :integer          default("no_print"), not null
#  lands_count(作業日報の土地数)                             :integer          default(17), not null
#  line_channel_access_token(LINEアクセストークン)           :text
#  line_channel_secret(LINEチャネルシークレット)             :text
#  location(位置)                                            :point            default(#<struct ActiveRecord::Point x=35.0, y=135.0>), not null
#  machines_count(作業日報の機械数)                          :integer          default(8), not null
#  name(組織名称)                                            :string(20)       not null
#  news_enabled(ニュース機能の利用)                          :boolean          default(FALSE), not null
#  print_job_timeout_minutes(印刷指示のタイムアウト(分))     :integer          default(10), not null
#  printer_token_digest(印刷エージェントのトークン(SHA-256)) :string(64)
#  term(現在の年度(期))                                      :integer          default(0), not null
#  url(URL)                                                  :string
#  workers_count(作業日報の作業者数)                         :integer          default(12), not null
#  created_at                                                :datetime
#  updated_at                                                :datetime
#  account_type_id(口座種別)                                 :integer          default("unset"), not null
#  broccoli_work_kind_id(ブロッコリ種別分類)                 :integer
#  broccoli_work_type_id(ブロッコリ作業分類)                 :integer
#  cleaning_id(清掃id)                                       :integer
#  contract_work_type_id(受託作業分類)                       :integer
#  harvesting_work_kind_id(稲刈作業種別)                     :integer
#  line_channel_id(LINEチャネルID)                           :string(20)
#  maintenance_id(機械保守id)                                :integer
#  rice_planting_id(田植作業種別)                            :integer
#  straw_id(稲わらid)                                        :integer
#  training_id(訓練id)                                       :integer
#  truck_id(軽トラID)                                        :integer
#  whole_crop_work_kind_id(WCS収穫分類)                      :integer
#
# Indexes
#
#  index_organizations_on_printer_token_digest  (printer_token_digest) UNIQUE
#
FactoryBot.define do
  factory :organization do
    name { "単価計算専用" }
    term { 2015 }

    # 実際の組織と同じく当期の年度(System)を持たせる。作業日の期内検証(#1351)が年度を引くため。
    after(:create) do |organization|
      next if organization.term.blank? || System.exists?(organization_id: organization.id, term: organization.term)

      System.create!(organization_id: organization.id, term: organization.term,
                     start_date: Date.new(organization.term, 1, 1), end_date: Date.new(organization.term, 12, 31))
    end
  end
end
