class AddBathroomsToListings < ActiveRecord::Migration[8.1]
  def change
    add_column :listings, :bathrooms, :integer
  end
end
