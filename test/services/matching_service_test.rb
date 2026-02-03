require "test_helper"

class MatchingServiceTest < ActiveSupport::TestCase
  def setup
    @service = MatchingService.new
    @agent = Agent.create!(telegram_id: "123", name: "Test Agent")
  end

  test "exact match on all criteria" do
    buyer = create_buyer(
      transaction_type: :sale,
      rooms_min: 2,
      rooms_max: 4,
      price_min: 1_000_000,
      price_max: 2_000_000,
      area_min_sqm: 80
    )
    buyer.buyer_property_types.create!(property_type: "apartment")
    buyer.buyer_districts.create!(district: "Monte-Carlo")

    listing = create_listing(
      transaction_type: :sale,
      property_type: "apartment",
      district: "Monte-Carlo",
      rooms: 3,
      price: 1_500_000,
      area_sqm: 100
    )

    matches = @service.find_matches_for_listing(listing)

    assert_equal 1, matches.size
    assert_equal buyer, matches.first.buyer
    assert_empty matches.first.flags
  end

  test "no match when transaction type differs" do
    buyer = create_buyer(transaction_type: :sale)
    listing = create_listing(transaction_type: :rental)

    matches = @service.find_matches_for_listing(listing)

    assert_empty matches
  end

  test "no match when property type not in buyer list" do
    buyer = create_buyer(transaction_type: :sale)
    buyer.buyer_property_types.create!(property_type: "apartment")

    listing = create_listing(transaction_type: :sale, property_type: "villa")

    matches = @service.find_matches_for_listing(listing)

    assert_empty matches
  end

  test "matches any property type when buyer has none specified" do
    buyer = create_buyer(transaction_type: :sale)
    # No property types specified

    listing = create_listing(transaction_type: :sale, property_type: "villa")

    matches = @service.find_matches_for_listing(listing)

    assert_equal 1, matches.size
  end

  test "soft margin match for price over budget" do
    buyer = create_buyer(
      transaction_type: :sale,
      price_max: 2_000_000
    )

    listing = create_listing(
      transaction_type: :sale,
      price: 2_150_000 # 7.5% over, within 10% margin
    )

    matches = @service.find_matches_for_listing(listing)

    assert_equal 1, matches.size
    assert_equal 1, matches.first.flags.size
    assert_equal :price, matches.first.flags.first.field
    assert_includes matches.first.flags.first.message, "150000"
  end

  test "no match when price exceeds soft margin" do
    buyer = create_buyer(
      transaction_type: :sale,
      price_max: 2_000_000
    )

    listing = create_listing(
      transaction_type: :sale,
      price: 2_300_000 # 15% over, exceeds 10% margin
    )

    matches = @service.find_matches_for_listing(listing)

    assert_empty matches
  end

  test "soft margin match for area under minimum" do
    buyer = create_buyer(
      transaction_type: :sale,
      area_min_sqm: 100
    )

    listing = create_listing(
      transaction_type: :sale,
      area_sqm: 95 # 5% under, within 10% margin
    )

    matches = @service.find_matches_for_listing(listing)

    assert_equal 1, matches.size
    assert_equal 1, matches.first.flags.size
    assert_equal :area, matches.first.flags.first.field
  end

  test "no match when parking required but listing has none" do
    buyer = create_buyer(
      transaction_type: :sale,
      parking_required: true
    )

    listing = create_listing(
      transaction_type: :sale,
      has_parking: false
    )

    matches = @service.find_matches_for_listing(listing)

    assert_empty matches
  end

  test "no match when mixed use not allowed but listing is mixed use" do
    buyer = create_buyer(
      transaction_type: :sale,
      mixed_use_allowed: false
    )

    listing = create_listing(
      transaction_type: :sale,
      mixed_use: true
    )

    matches = @service.find_matches_for_listing(listing)

    assert_empty matches
  end

  test "excludes already notified buyers" do
    buyer = create_buyer(transaction_type: :sale)
    listing = create_listing(transaction_type: :sale)

    # Create existing notification
    Notification.create!(buyer:, listing:, sent_at: Time.current)

    matches = @service.find_new_matches_for_listing(listing)

    assert_empty matches
  end

  private

  def create_buyer(attrs = {})
    @agent.buyers.create!({
      name: "Test Buyer",
      transaction_type: :sale
    }.merge(attrs))
  end

  def create_listing(attrs = {})
    Listing.create!({
      external_id: SecureRandom.uuid,
      source: :scraped,
      visibility: :shared,
      transaction_type: :sale,
      url: "https://example.com/listing",
      synced_at: Time.current
    }.merge(attrs))
  end
end
