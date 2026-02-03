class BuyerPropertyType < ApplicationRecord
  belongs_to :buyer

  validates :property_type, presence: true
end
