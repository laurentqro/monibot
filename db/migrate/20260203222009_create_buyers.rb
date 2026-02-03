class CreateBuyers < ActiveRecord::Migration[8.1]
  def change
    create_table :buyers do |t|
      t.references :agent, null: false, foreign_key: true
      t.string :name
      t.string :phone
      t.integer :transaction_type
      t.integer :rooms_min
      t.integer :rooms_max
      t.integer :price_min
      t.integer :price_max
      t.integer :area_min_sqm
      t.integer :area_max_sqm
      t.boolean :parking_required
      t.boolean :furnished_required
      t.boolean :mixed_use_allowed
      t.boolean :active, default: true

      t.timestamps
    end
  end
end
