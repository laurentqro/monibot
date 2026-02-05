class Agent < ApplicationRecord
  has_many :buyers, dependent: :destroy
  has_many :listings, dependent: :nullify

  scope :approved, -> { where(approved: true) }

  validates :telegram_id, presence: true, uniqueness: true
  validates :name, presence: true
end
