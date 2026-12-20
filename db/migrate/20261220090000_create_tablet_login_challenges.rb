class CreateTabletLoginChallenges < ActiveRecord::Migration[8.1]
  def change
    create_table :tablet_login_challenges, comment: 'タブレットログイン番号認証' do |t|
      t.string   :token, null: false, limit: 36, comment: '認証識別子'
      t.integer  :user_id, null: true, comment: '利用者(IDが存在しない場合はNULL)'
      t.string   :hashed_code, null: false, limit: 64, default: "", comment: 'ハッシュ化認証番号'
      t.inet     :ip_address, null: false, comment: '発行元IPアドレス'
      t.datetime :sent_at, null: true, comment: '認証番号送信日時'
      t.datetime :expires_at, null: false, comment: '有効期限'
      t.datetime :consumed_at, null: true, comment: '使用日時'

      t.timestamps
    end

    add_index :tablet_login_challenges, :token, unique: true
    add_index :tablet_login_challenges, [:ip_address, :created_at]
    add_index :tablet_login_challenges, [:user_id, :sent_at]
  end
end
