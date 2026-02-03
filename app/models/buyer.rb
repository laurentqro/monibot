class Buyer < ApplicationRecord
  belongs_to :agent
  has_many :buyer_property_types, dependent: :destroy
  has_many :buyer_districts, dependent: :destroy
  has_many :notifications, dependent: :destroy

  enum :transaction_type, { sale: 0, rental: 1 }

  validates :name, presence: true
  validates :transaction_type, presence: true

  scope :active, -> { where(active: true) }

  def property_types
    buyer_property_types.pluck(:property_type)
  end

  def districts
    buyer_districts.pluck(:district)
  end
end
