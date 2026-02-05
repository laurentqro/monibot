class MarketDigest < ApplicationRecord
  serialize :data, coder: JSON

  validates :data, :computed_at, presence: true

  scope :recent, -> { order(computed_at: :desc) }

  RESIDENTIAL_TYPES = %w[apartment penthouse duplex villa].freeze
  COMMERCIAL_TYPES = %w[commercial].freeze

  def self.compute!
    data = {
      price_per_sqm_by_district: compute_price_per_sqm_by_district,
      new_listings_velocity: compute_new_listings_velocity,
      supply_by_segment: compute_supply_by_segment,
      rental_yield: compute_rental_yield,
      total_active: Listing.count
    }

    create!(data: data, computed_at: Time.current)
  end

  class << self
    private

    def compute_price_per_sqm_by_district
      Listing
        .where(transaction_type: :sale)
        .where.not(price: nil)
        .where.not(area_sqm: nil)
        .where("area_sqm > 0")
        .group(:district)
        .order(Arel.sql("ROUND(AVG(price * 1.0 / area_sqm)) DESC"))
        .pluck(:district, Arel.sql("ROUND(AVG(price * 1.0 / area_sqm))"))
        .to_h
        .transform_values(&:to_i)
    end

    def compute_new_listings_velocity
      counts = Listing
        .where("created_at >= ?", 7.days.ago)
        .group(:transaction_type)
        .count

      { sale: counts.fetch("sale", 0), rental: counts.fetch("rental", 0) }
    end

    def compute_supply_by_segment
      rows = Listing
        .group(:district, :property_type)
        .count

      by_district = {}
      rows.each do |(district, property_type), count|
        by_district[district] ||= {}
        by_district[district][property_type] = count
      end

      by_district.sort_by { |_, types| -types.values.sum }.to_h
    end

    def compute_rental_yield
      {
        residential: yield_for_types(RESIDENTIAL_TYPES),
        commercial: yield_for_types(COMMERCIAL_TYPES)
      }
    end

    def yield_for_types(property_types)
      rentals = Listing
        .where(transaction_type: :rental)
        .where(property_type: property_types)
        .where.not(price: nil)
        .group(:district)
        .average(:price)

      sales = Listing
        .where(transaction_type: :sale)
        .where(property_type: property_types)
        .where.not(price: nil)
        .group(:district)
        .average(:price)

      districts_with_both = rentals.keys & sales.keys

      result = {}
      districts_with_both.each do |district|
        avg_monthly_rent = rentals[district].to_f
        avg_sale_price = sales[district].to_f
        next if avg_sale_price.zero?

        result[district] = (avg_monthly_rent * 12 / avg_sale_price * 100).round(1)
      end

      result.sort_by { |_, v| -v }.to_h
    end
  end
end
