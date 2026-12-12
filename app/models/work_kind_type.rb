# == Schema Information
#
# Table name: work_kind_types(作業種別分類対応マスタ)
#
#  id(作業種別分類対応マスタ)     :integer          not null, primary key
#  organization_id(組織)          :bigint           not null
#  work_category_id(作業カテゴリ) :bigint           not null
#  work_kind_id(作業種別)         :integer
#
# Indexes
#
#  index_work_kind_types_on_organization_id   (organization_id)
#  index_work_kind_types_on_work_category_id  (work_category_id)
#
# Foreign Keys
#
#  fk_rails_...                              (organization_id => organizations.id)
#  fk_rails_...                              (work_category_id => work_categories.id)
#  fk_work_kind_types_organization_category  ([organization_id, work_category_id] => work_categories[organization_id, id])
#  fk_work_kind_types_organization_kind      ([organization_id, work_kind_id] => work_kinds[organization_id, id])
#

class WorkKindType < ApplicationRecord
  belongs_to :organization
  belongs_to :work_kind
  belongs_to :category, class_name: "WorkCategory", foreign_key: "work_category_id"

  before_validation :set_organization_from_parents
  validate :organization_matches_category_and_work_kind

  private

  # 作業種別の組織を優先する(作業種別の保守画面でカテゴリを選ぶため)
  def set_organization_from_parents
    self.organization_id ||= work_kind&.organization_id || category&.organization_id
  end

  def organization_matches_category_and_work_kind
    errors.add(:work_category_id, "は作業種別と同じ組織の作業カテゴリを選択してください") if mismatched?(category)
    errors.add(:work_kind_id, "は作業カテゴリと同じ組織の作業種別を選択してください") if mismatched?(work_kind)
  end

  def mismatched?(parent)
    parent.present? && parent.organization_id != organization_id
  end
end
