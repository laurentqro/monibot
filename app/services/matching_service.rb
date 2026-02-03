class MatchingService
  SOFT_MARGIN = 0.10 # 10% margin for near-misses

  Match = Data.define(:buyer, :listing, :flags)
  Flag = Data.define(:field, :message)

  def find_matches_for_listing(listing)
    Buyer.active.includes(:buyer_property_types, :buyer_districts).filter_map do |buyer|
      match_result = matches?(buyer, listing)
      next unless match_result[:matches]

      Match.new(buyer:, listing:, flags: match_result[:flags])
    end
  end

  def find_new_matches_for_listing(listing)
    already_notified_buyer_ids = listing.notifications.pluck(:buyer_id)

    find_matches_for_listing(listing).reject do |match|
      already_notified_buyer_ids.include?(match.buyer.id)
    end
  end

  private

  def matches?(buyer, listing)
    flags = []

    # Transaction type must match exactly
    return { matches: false } unless buyer.transaction_type == listing.transaction_type

    # Property type check (empty = any)
    property_types = buyer.property_types
    if property_types.any? && !property_types.include?(listing.property_type)
      return { matches: false }
    end

    # District check (empty = any)
    districts = buyer.districts
    if districts.any? && !districts.include?(listing.district)
      return { matches: false }
    end

    # Rooms check with exact boundaries (no soft margin)
    if buyer.rooms_min.present? && listing.rooms.present? && listing.rooms < buyer.rooms_min
      return { matches: false }
    end
    if buyer.rooms_max.present? && listing.rooms.present? && listing.rooms > buyer.rooms_max
      return { matches: false }
    end

    # Price check with soft margins
    price_result = check_with_margin(
      value: listing.price,
      min: buyer.price_min,
      max: buyer.price_max,
      field: :price,
      unit: "€"
    )
    return { matches: false } unless price_result[:within_margin]
    flags.concat(price_result[:flags])

    # Area check with soft margins
    area_result = check_with_margin(
      value: listing.area_sqm,
      min: buyer.area_min_sqm,
      max: buyer.area_max_sqm,
      field: :area,
      unit: "m²"
    )
    return { matches: false } unless area_result[:within_margin]
    flags.concat(area_result[:flags])

    # Parking required check
    if buyer.parking_required == true && listing.has_parking != true
      return { matches: false }
    end

    # Furnished required check
    if buyer.furnished_required == true && listing.furnished != true
      return { matches: false }
    end

    # Mixed use check (if not allowed, listing must not be mixed use)
    if buyer.mixed_use_allowed == false && listing.mixed_use == true
      return { matches: false }
    end

    { matches: true, flags: }
  end

  def check_with_margin(value:, min:, max:, field:, unit:)
    flags = []

    return { within_margin: true, flags: } if value.nil?

    # Check minimum with soft margin
    if min.present?
      hard_min = min
      soft_min = (min * (1 - SOFT_MARGIN)).to_i

      if value < soft_min
        return { within_margin: false, flags: }
      elsif value < hard_min
        diff = hard_min - value
        flags << Flag.new(
          field:,
          message: "#{diff} #{unit} under minimum (wanted #{min}+ #{unit})"
        )
      end
    end

    # Check maximum with soft margin
    if max.present?
      hard_max = max
      soft_max = (max * (1 + SOFT_MARGIN)).to_i

      if value > soft_max
        return { within_margin: false, flags: }
      elsif value > hard_max
        diff = value - hard_max
        flags << Flag.new(
          field:,
          message: "#{diff} #{unit} over maximum (max #{max} #{unit})"
        )
      end
    end

    { within_margin: true, flags: }
  end
end
