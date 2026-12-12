class AddPrinterSettingsToOrganizations < ActiveRecord::Migration[8.1]
  def change
    change_table :organizations, bulk: true do |t|
      t.integer :print_job_timeout_minutes, null: false, default: 10, comment: "印刷指示のタイムアウト(分)"
      t.string :printer_token_digest, limit: 64, comment: "印刷エージェントのトークン(SHA-256)"
    end
    add_index :organizations, :printer_token_digest, unique: true
  end
end
