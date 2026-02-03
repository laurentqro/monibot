class CreateBuyerDistricts < ActiveRecord::Migration[8.1]
  def change
    create_table :buyer_districts do |t|
      t.references :buyer, null: false, foreign_key: true
      t.string :district

      t.timestamps
    end
  end
end
