class CreateMarketDigests < ActiveRecord::Migration[8.1]
  def change
    create_table :market_digests do |t|
      t.text :data, null: false
      t.datetime :computed_at, null: false
      t.timestamps
    end

    add_index :market_digests, :computed_at
  end
end
