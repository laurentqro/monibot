class AddAgencyNameToListings < ActiveRecord::Migration[8.1]
  def change
    add_column :listings, :agency_name, :string
  end
end
