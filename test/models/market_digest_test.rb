require "test_helper"

class MarketDigestTest < ActiveSupport::TestCase
  test "compute! creates a record with correct data structure" do
    create_listing(transaction_type: :sale, district: "Monte-Carlo", price: 1_000_000, area_sqm: 20)

    digest = MarketDigest.compute!

    assert digest.persisted?
    assert digest.computed_at.present?
    assert_kind_of Hash, digest.data
    %w[price_per_sqm_by_district new_listings_velocity supply_by_segment rental_yield total_active].each do |key|
      assert digest.data.key?(key), "Missing key: #{key}"
    end
  end

  # --- Price per m² ---

  test "price_per_sqm groups by district and sorts desc" do
    create_listing(transaction_type: :sale, district: "Monte-Carlo", price: 2_000_000, area_sqm: 40)
    create_listing(transaction_type: :sale, district: "Fontvieille", price: 500_000, area_sqm: 20)

    digest = MarketDigest.compute!
    prices = digest.data["price_per_sqm_by_district"]

    assert_equal 50_000, prices["Monte-Carlo"]
    assert_equal 25_000, prices["Fontvieille"]
    assert_equal %w[Monte-Carlo Fontvieille], prices.keys
  end

  test "price_per_sqm excludes rentals" do
    create_listing(transaction_type: :rental, district: "Monte-Carlo", price: 5_000, area_sqm: 50)

    digest = MarketDigest.compute!

    assert_empty digest.data["price_per_sqm_by_district"]
  end

  test "price_per_sqm excludes listings with nil price or area" do
    create_listing(transaction_type: :sale, district: "Monte-Carlo", price: nil, area_sqm: 50)
    create_listing(transaction_type: :sale, district: "Fontvieille", price: 500_000, area_sqm: nil)

    digest = MarketDigest.compute!

    assert_empty digest.data["price_per_sqm_by_district"]
  end

  # --- Velocity ---

  test "velocity counts only last 7 days" do
    create_listing(transaction_type: :sale, created_at: 3.days.ago)
    create_listing(transaction_type: :sale, created_at: 6.days.ago)
    create_listing(transaction_type: :rental, created_at: 1.day.ago)
    create_listing(transaction_type: :sale, created_at: 8.days.ago) # too old

    digest = MarketDigest.compute!
    velocity = digest.data["new_listings_velocity"]

    assert_equal 2, velocity["sale"]
    assert_equal 1, velocity["rental"]
  end

  test "velocity handles zero listings" do
    digest = MarketDigest.compute!
    velocity = digest.data["new_listings_velocity"]

    assert_equal 0, velocity["sale"]
    assert_equal 0, velocity["rental"]
  end

  # --- Supply by segment ---

  test "supply groups by district and property type, sorted by total" do
    3.times { create_listing(district: "Monte-Carlo", property_type: "apartment") }
    2.times { create_listing(district: "Monte-Carlo", property_type: "penthouse") }
    1.times { create_listing(district: "Fontvieille", property_type: "apartment") }

    digest = MarketDigest.compute!
    supply = digest.data["supply_by_segment"]

    assert_equal %w[Monte-Carlo Fontvieille], supply.keys
    assert_equal 3, supply["Monte-Carlo"]["apartment"]
    assert_equal 2, supply["Monte-Carlo"]["penthouse"]
    assert_equal 1, supply["Fontvieille"]["apartment"]
  end

  # --- Rental yield ---

  test "rental yield separates residential and commercial" do
    # Residential: apartment in Fontvieille
    create_listing(transaction_type: :rental, district: "Fontvieille", property_type: "apartment", price: 3_000)
    create_listing(transaction_type: :sale, district: "Fontvieille", property_type: "apartment", price: 1_000_000)

    # Commercial: commercial in Monte-Carlo
    create_listing(transaction_type: :rental, district: "Monte-Carlo", property_type: "commercial", price: 5_000)
    create_listing(transaction_type: :sale, district: "Monte-Carlo", property_type: "commercial", price: 1_000_000)

    digest = MarketDigest.compute!
    yields = digest.data["rental_yield"]

    assert_in_delta 3.6, yields["residential"]["Fontvieille"], 0.1
    assert_in_delta 6.0, yields["commercial"]["Monte-Carlo"], 0.1
    assert_nil yields["residential"]["Monte-Carlo"]
    assert_nil yields["commercial"]["Fontvieille"]
  end

  test "rental yield excludes districts with only sales or only rentals" do
    create_listing(transaction_type: :sale, district: "Monte-Carlo", property_type: "apartment", price: 2_000_000)
    # No rental in Monte-Carlo

    digest = MarketDigest.compute!

    assert_empty digest.data["rental_yield"]["residential"]
  end

  # --- Empty database ---

  test "empty database returns digest with empty and zero values" do
    digest = MarketDigest.compute!

    assert_empty digest.data["price_per_sqm_by_district"]
    assert_equal({ "sale" => 0, "rental" => 0 }, digest.data["new_listings_velocity"])
    assert_empty digest.data["supply_by_segment"]
    assert_empty digest.data["rental_yield"]["residential"]
    assert_empty digest.data["rental_yield"]["commercial"]
    assert_equal 0, digest.data["total_active"]
  end

  private

  def create_listing(attrs = {})
    Listing.create!({
      external_id: SecureRandom.uuid,
      source: :scraped,
      visibility: :shared,
      transaction_type: :sale,
      property_type: "apartment",
      district: "Monte-Carlo",
      url: "https://example.com/listing",
      synced_at: Time.current
    }.merge(attrs))
  end
end
