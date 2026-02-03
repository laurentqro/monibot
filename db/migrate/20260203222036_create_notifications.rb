class CreateNotifications < ActiveRecord::Migration[8.1]
  def change
    create_table :notifications do |t|
      t.references :buyer, null: false, foreign_key: true
      t.references :listing, null: false, foreign_key: true
      t.datetime :sent_at

      t.timestamps
    end

    add_index :notifications, [:buyer_id, :listing_id], unique: true
  end
end
