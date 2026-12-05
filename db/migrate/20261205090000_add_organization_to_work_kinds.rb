class AddOrganizationToWorkKinds < ActiveRecord::Migration[8.1]
  def up
    default_org_id = select_value("SELECT id FROM organizations ORDER BY id LIMIT 1").to_i
    raise ActiveRecord::IrreversibleMigration, "organizations is empty" if default_org_id.zero?

    # (organization_id, id) の一意インデックスと先頭列が重複するため、単独のインデックスは作らない
    add_reference :work_kinds, :organization, null: true, index: false, foreign_key: true, comment: "組織"
    execute "UPDATE work_kinds SET organization_id = #{default_org_id}"
    add_index :work_kinds, [:organization_id, :id], unique: true, name: :work_kinds_2nd

    # 作業種別⇔作業カテゴリは、作業カテゴリの組織で埋める
    add_reference :work_kind_types, :organization, null: true, foreign_key: true, comment: "組織"
    execute <<~SQL.squish
      UPDATE work_kind_types SET organization_id = work_categories.organization_id
        FROM work_categories WHERE work_categories.id = work_kind_types.work_category_id
    SQL
    # NULL の行には複合外部キーが効かないため、NOT NULL にする(作業カテゴリの組織は NOT NULL)
    change_column_null :work_kind_types, :organization_id, false

    mismatched = select_value(<<~SQL.squish).to_i
      SELECT COUNT(*) FROM work_kind_types
        LEFT OUTER JOIN work_kinds ON work_kinds.id = work_kind_types.work_kind_id
        WHERE work_kind_types.work_kind_id IS NOT NULL
          AND (work_kinds.id IS NULL OR work_kinds.organization_id <> work_kind_types.organization_id)
    SQL
    raise "work_kind_types: 作業種別と作業カテゴリの組織が異なる(または作業種別が存在しない)行が#{mismatched}件あります" if mismatched.positive?

    # 作業種別・作業カテゴリの両方と組織を一致させる複合外部キー
    add_foreign_key :work_kind_types, :work_kinds,
                    column: [:organization_id, :work_kind_id], primary_key: [:organization_id, :id],
                    name: :fk_work_kind_types_organization_kind
    add_foreign_key :work_kind_types, :work_categories,
                    column: [:organization_id, :work_category_id], primary_key: [:organization_id, :id],
                    name: :fk_work_kind_types_organization_category
  end

  def down
    remove_foreign_key :work_kind_types, name: :fk_work_kind_types_organization_category
    remove_foreign_key :work_kind_types, name: :fk_work_kind_types_organization_kind
    remove_reference :work_kind_types, :organization, index: true, foreign_key: true

    remove_index :work_kinds, name: :work_kinds_2nd
    remove_reference :work_kinds, :organization, index: false, foreign_key: true
  end
end
