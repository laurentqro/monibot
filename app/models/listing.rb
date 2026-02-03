class Listing < ApplicationRecord
  belongs_to :agent, optional: true
  has_many :notifications, dependent: :destroy

  enum :source, { scraped: 0, manual: 1 }
  enum :visibility, { shared: 0, private_listing: 1 }
  enum :transaction_type, { sale: 0, rental: 1 }

  validates :external_id, presence: true, uniqueness: true
  validates :transaction_type, presence: true
  validates :url, presence: true

  scope :recent, -> { where("synced_at > ?", 24.hours.ago) }
end
