class Notification < ApplicationRecord
  belongs_to :buyer
  belongs_to :listing

  validates :buyer_id, uniqueness: { scope: :listing_id }
end
