class CreateBuyerPropertyTypes < ActiveRecord::Migration[8.1]
  def change
    create_table :buyer_property_types do |t|
      t.references :buyer, null: false, foreign_key: true
      t.string :property_type

      t.timestamps
    end
  end
end
