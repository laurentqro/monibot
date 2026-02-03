class CreateListings < ActiveRecord::Migration[8.1]
  def change
    create_table :listings do |t|
      t.string :external_id
      t.references :agent, null: true, foreign_key: true
      t.integer :source
      t.integer :visibility
      t.integer :transaction_type
      t.string :property_type
      t.string :district
      t.integer :rooms
      t.integer :price
      t.integer :area_sqm
      t.boolean :has_parking
      t.boolean :furnished
      t.boolean :mixed_use
      t.string :url
      t.datetime :synced_at

      t.timestamps
    end
    add_index :listings, :external_id, unique: true
  end
end
