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

class Organization < ApplicationRecord
  enum :daily_worker, { no_print: 0, print_home: 1, print_section: 2 }
  enum :account_type_id, { unset: 0, regular: 1, current: 2, savings: 4 }, prefix: true

  encrypts :line_channel_access_token
  encrypts :line_channel_secret

  validates :name, presence: true
  validates :workers_count, presence: true
  validates :lands_count, presence: true
  validates :machines_count, presence: true
  validates :chemicals_count, presence: true
  validates :daily_worker, presence: true

  validates :name, length: { maximum: 20 }, if: proc { |x| x.name.present? }
  validates :consignor_code, length: { maximum: 10 }, if: proc { |x| x.consignor_code.present? }
  validates :consignor_code, format: { with: /\A\d+\z/ }, if: proc { |x| x.consignor_code.present? }
  validates :consignor_name, length: { maximum: 40 }, if: proc { |x| x.consignor_name.present? }
  validates :bank_code, length: { is: 4 }, format: { with: /\A\d+\z/ }, if: proc { |x| x.bank_code.present? }
  validates :branch_code, length: { is: 3 }, format: { with: /\A\d+\z/ }, if: proc { |x| x.branch_code.present? }
  validates :account_number, length: { is: 7 }, format: { with: /\A\d+\z/ }, if: proc { |x| x.account_number.present? }
  validates :url, length: { maximum: 255 }, if: proc { |x| x.name.present? }
  validates :line_channel_id, length: { maximum: 20 }, if: proc { |x| x.line_channel_id.present? }
  validates :print_job_timeout_minutes,
            numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 60 }

  # #1380 作業種別の既定値(同じ組織の作業種別に限る)
  WORK_KIND_ATTRIBUTES = [
    :broccoli_work_kind_id, :rice_planting_id, :whole_crop_work_kind_id, :maintenance_id,
    :cleaning_id, :harvesting_work_kind_id, :training_id
  ].freeze

  validate :work_types_belong_to_organization
  validate :work_kinds_belong_to_organization

  belongs_to :broccoli_work_type, class_name: "WorkType"
  belongs_to :broccoli_work_kind, class_name: "WorkKind"
  belongs_to :rice_planting, class_name: "WorkKind"
  belongs_to :whole_crop, class_name: "WorkKind"
  belongs_to :contract, class_name: "WorkType"
  belongs_to :harvesting, class_name: "WorkKind"
  belongs_to :truck, class_name: "MachineType"

  has_many :users, dependent: :destroy
  has_many :systems, dependent: :destroy

  # #1443 ニュース機能(クロール・配信・画面表示)を使う組織
  scope :news_enabled, -> { where(news_enabled: true) }

  # 印刷エージェント(ラズパイ)の認証トークン。DBにはSHA-256だけを保存する
  def self.authenticate_printer_token(token)
    return nil if token.blank?

    find_by(printer_token_digest: printer_token_digest(token))
  end

  def self.printer_token_digest(token)
    Digest::SHA256.hexdigest(token)
  end

  # 新しいトークンを発行して返す(古いトークンは無効になる)。トークンはこの戻り値でしか分からない
  def issue_printer_token!
    token = SecureRandom.urlsafe_base64(32)
    update!(printer_token_digest: self.class.printer_token_digest(token))
    token
  end

  def revoke_printer_token!
    update!(printer_token_digest: nil)
  end

  def printer_token_issued?
    printer_token_digest.present?
  end

  def self.term(organization = nil)
    organization&.term || 0
  end

  def get_system(date)
    System.get_system(date, id)
  end

  def get_term(date)
    get_system(date || Time.zone.today)&.term
  end

  def update_term!(term)
    transaction do
      update!(term: term)

      users.find_each do |user|
        user.update!(term: term)
      end
    end
  end

  private

  def work_types_belong_to_organization
    [:broccoli_work_type_id, :contract_work_type_id, :straw_id].each do |attribute|
      next unless will_save_change_to_attribute?(attribute)

      work_type_id = self[attribute]
      next if work_type_id.blank? || WorkType.for_organization(id).exists?(id: work_type_id)

      errors.add(attribute, "は同じ組織の作業分類を選択してください")
    end
  end

  # #1380 作業種別の既定値は同じ組織の作業種別に限る
  def work_kinds_belong_to_organization
    WORK_KIND_ATTRIBUTES.each do |attribute|
      next unless will_save_change_to_attribute?(attribute)

      work_kind_id = self[attribute]
      next if work_kind_id.blank? || WorkKind.for_organization(id).exists?(id: work_kind_id)

      errors.add(attribute, "は同じ組織の作業種別を選択してください")
    end
  end
end
