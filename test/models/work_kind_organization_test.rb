require 'test_helper'

class WorkKindOrganizationTest < ActiveSupport::TestCase
  setup do
    @organization = organizations(:org)
    @other_organization = organizations(:org2)
    @work_kind = work_kinds(:work_kind_taue)
    @category = work_categories(:category_rice)
    @other_category = work_categories(:category_rice_org2)
  end

  test "作業種別マスタの既存データは組織に属している" do
    assert_equal @organization.id, @work_kind.organization_id
    assert_equal @organization.id, work_kind_types(:work_kind_types0).organization_id
  end

  test "組織で作業種別マスタを絞り込める" do
    other_work_kind = create_work_kind(@other_organization)

    assert_includes WorkKind.for_organization(@organization), @work_kind
    assert_not_includes WorkKind.for_organization(@organization), other_work_kind
    assert_includes WorkKind.for_organization(@other_organization.id), other_work_kind
  end

  test "組織を指定しない作業種別⇔カテゴリは作業種別の組織になる" do
    work_kind_type = WorkKindType.create!(work_kind: @work_kind, category: work_categories(:category_change))

    assert_equal @organization.id, work_kind_type.organization_id
  end

  test "作業種別と組織が異なる作業カテゴリはバリデーションで拒否する" do
    work_kind_type = WorkKindType.new(work_kind: @work_kind, category: @other_category)

    assert_not work_kind_type.valid?
    assert_includes work_kind_type.errors[:work_category_id], "は作業種別と同じ組織の作業カテゴリを選択してください"
  end

  test "作業カテゴリと組織が異なる作業種別はバリデーションで拒否する" do
    work_kind_type = WorkKindType.new(organization: @other_organization, work_kind: @work_kind,
                                      category: @other_category)

    assert_not work_kind_type.valid?
    assert_includes work_kind_type.errors[:work_kind_id], "は作業カテゴリと同じ組織の作業種別を選択してください"
  end

  test "作業種別のカテゴリに他組織のカテゴリを追加できない" do
    assert_raises(ActiveRecord::RecordInvalid) do
      @work_kind.categories << @other_category
    end
  end

  test "DBは作業種別・作業カテゴリと組織が異なる作業種別⇔カテゴリを拒否する" do
    work_kind_type = work_kind_types(:work_kind_types0)
    other_work_kind = create_work_kind(@other_organization)

    assert_raises(ActiveRecord::InvalidForeignKey) { update_skipping_validation(work_kind_type, work_category_id: @other_category.id) }
    assert_raises(ActiveRecord::InvalidForeignKey) { update_skipping_validation(work_kind_type, work_kind_id: other_work_kind.id) }
    assert_raises(ActiveRecord::InvalidForeignKey) { update_skipping_validation(work_kind_type, organization_id: @other_organization.id) }
    assert_raises(ActiveRecord::NotNullViolation) { update_skipping_validation(work_kind_type, organization_id: nil) }
  end

  private

  # DB制約の確認のためモデル検証を通さない。
  def update_skipping_validation(record, attributes)
    record.class.transaction(requires_new: true) { record.update_columns(attributes) } # rubocop:disable Rails/SkipsModelValidations
  end

  def create_work_kind(organization)
    work_kind = WorkKind.new(organization: organization, name: "別組織", phonetic: "べつそしき", display_order: 999,
                             cost_type: cost_types(:cost_types1))
    work_kind.term = 2015
    work_kind.price = 0
    work_kind.save!
    work_kind
  end
end
