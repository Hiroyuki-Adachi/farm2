class RemoveViewMonthFromUsers < ActiveRecord::Migration[8.1]
  def change
    remove_column :users, :view_month, :integer, array: true, default: [1, 4, 8], null: false, comment: "表示切替月"
  end
end
