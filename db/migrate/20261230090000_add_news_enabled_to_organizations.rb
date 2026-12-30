class AddNewsEnabledToOrganizations < ActiveRecord::Migration[8.1]
  def change
    add_column :organizations, :news_enabled, :boolean, null: false, default: false, comment: "ニュース機能の利用"
  end
end
