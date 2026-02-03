class BuyerDistrict < ApplicationRecord
  belongs_to :buyer

  validates :district, presence: true
end
