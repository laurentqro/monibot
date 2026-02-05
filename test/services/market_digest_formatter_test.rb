require "test_helper"

class MarketDigestFormatterTest < ActiveSupport::TestCase
  def setup
    @formatter = MarketDigestFormatter.new
  end

  test "header includes date and total active" do
    digest = build_digest(total_active: 127)

    result = @formatter.format(digest)

    assert_includes result, "Digest Hebdomadaire du Marché"
    assert_includes result, "127 biens actifs"
  end

  test "price per sqm section renders districts" do
    digest = build_digest(price_per_sqm_by_district: { "Monte-Carlo" => 55200, "Larvotto" => 48000 })

    result = @formatter.format(digest)

    assert_includes result, "Prix moyen au m²"
    assert_includes result, "Monte-Carlo: 55 200 €/m²"
    assert_includes result, "Larvotto: 48 000 €/m²"
  end

  test "velocity section shows sale and rental counts" do
    digest = build_digest(new_listings_velocity: { "sale" => 9, "rental" => 5 })

    result = @formatter.format(digest)

    assert_includes result, "14 nouveaux biens"
    assert_includes result, "Ventes: 9"
    assert_includes result, "Locations: 5"
  end

  test "velocity section handles zero" do
    digest = build_digest(new_listings_velocity: { "sale" => 0, "rental" => 0 })

    result = @formatter.format(digest)

    assert_includes result, "Aucun nouveau bien"
  end

  test "supply section renders district breakdown" do
    digest = build_digest(supply_by_segment: {
      "Monte-Carlo" => { "apartment" => 20, "penthouse" => 8 }
    })

    result = @formatter.format(digest)

    assert_includes result, "Offre par quartier"
    assert_includes result, "Monte-Carlo (28): 20 apartment, 8 penthouse"
  end

  test "rental yield shows residential and commercial subsections" do
    digest = build_digest(rental_yield: {
      "residential" => { "Fontvieille" => 3.8 },
      "commercial" => { "Monte-Carlo" => 5.4 }
    })

    result = @formatter.format(digest)

    assert_includes result, "Rendement locatif"
    assert_includes result, "Résidentiel:"
    assert_includes result, "Fontvieille: 3.8%"
    assert_includes result, "Commercial:"
    assert_includes result, "Monte-Carlo: 5.4%"
  end

  test "empty price data renders gracefully" do
    digest = build_digest(price_per_sqm_by_district: {})

    result = @formatter.format(digest)

    assert_includes result, "Aucune donnée disponible"
  end

  test "empty rental yield renders gracefully" do
    digest = build_digest(rental_yield: { "residential" => {}, "commercial" => {} })

    result = @formatter.format(digest)

    assert_match(/Rendement.*Aucune donnée disponible/m, result)
  end

  test "footer is present" do
    digest = build_digest

    result = @formatter.format(digest)

    assert_includes result, "Bon courage pour la semaine"
  end

  private

  def build_digest(overrides = {})
    data = {
      "price_per_sqm_by_district" => {},
      "new_listings_velocity" => { "sale" => 0, "rental" => 0 },
      "supply_by_segment" => {},
      "rental_yield" => { "residential" => {}, "commercial" => {} },
      "total_active" => 0
    }.merge(overrides.transform_keys(&:to_s))

    MarketDigest.new(data: data, computed_at: Time.zone.local(2026, 2, 3, 8, 0))
  end
end
