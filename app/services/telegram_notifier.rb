class TelegramNotifier
  def notify_match(match)
    buyer = match.buyer
    listing = match.listing
    agent = buyer.agent

    # Check if already notified
    return false if Notification.exists?(buyer:, listing:)

    message = format_notification(buyer, listing, match.flags)
    send_notification(agent.telegram_id, message, listing.url, image_url: listing.image_url)

    Notification.create!(buyer:, listing:, sent_at: Time.current)
    true
  rescue => e
    Rails.logger.error "[TelegramNotifier] Failed to notify: #{e.message}"
    false
  end

  def notify_matches(matches)
    sent_count = 0
    matches.each do |match|
      sent_count += 1 if notify_match(match)
    end
    sent_count
  end

  private

  def format_notification(buyer, listing, flags)
    lines = []

    # Header
    lines << "🏠 Nouveau bien pour <b>#{buyer.name}</b>"
    lines << ""

    # Property summary
    transaction = listing.sale? ? "Vente" : "Location"
    summary = "#{transaction} · #{listing.property_type.capitalize}"
    summary += " #{listing.rooms} pièces" if listing.rooms
    lines << "<b>#{summary}</b>"

    # Details
    lines << listing.district if listing.district.present?
    lines << listing.agency_name if listing.agency_name.present?
    lines << format_price(listing.price) if listing.price
    lines << "#{listing.area_sqm} m²" if listing.area_sqm
    lines << "#{listing.bathrooms} sdb" if listing.bathrooms
    lines << "Parking inclus" if listing.has_parking
    lines << "Meublé" if listing.furnished

    lines << ""

    # Match criteria
    criteria = []
    criteria << "quartier" if buyer.districts.empty? || buyer.districts.include?(listing.district)
    criteria << "pièces" if rooms_match?(buyer, listing)
    criteria << "budget" if price_exact_match?(buyer, listing)
    criteria << "parking" if buyer.parking_required && listing.has_parking
    criteria << "meublé" if buyer.furnished_required && listing.furnished

    lines << "✅ #{criteria.join(" · ")}" if criteria.any?

    # Near-miss warnings
    flags.each do |flag|
      lines << "⚠️ #{translate_flag(flag)}"
    end

    lines << ""

    # Contact
    lines << "<a href=\"tel:#{buyer.phone}\">#{buyer.phone}</a>" if buyer.phone.present?

    lines.join("\n")
  end

  def format_price(price)
    return "" unless price

    if price >= 1_000_000
      millions = price / 1_000_000.0
      "#{number_with_delimiter(millions.round(2))} M €"
    else
      "#{number_with_delimiter(price)} €"
    end
  end

  def number_with_delimiter(number)
    number.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\\1 ').reverse
  end

  def rooms_match?(buyer, listing)
    return true if buyer.rooms_min.nil? && buyer.rooms_max.nil?
    return false if listing.rooms.nil?

    (buyer.rooms_min.nil? || listing.rooms >= buyer.rooms_min) &&
      (buyer.rooms_max.nil? || listing.rooms <= buyer.rooms_max)
  end

  def price_exact_match?(buyer, listing)
    return true if buyer.price_min.nil? && buyer.price_max.nil?
    return false if listing.price.nil?

    (buyer.price_min.nil? || listing.price >= buyer.price_min) &&
      (buyer.price_max.nil? || listing.price <= buyer.price_max)
  end

  def translate_flag(flag)
    case flag.field
    when :price
      flag.message
        .gsub("under minimum", "en-dessous du budget minimum")
        .gsub("over maximum", "au-dessus du budget")
        .gsub("wanted", "voulu")
        .gsub("max", "max")
    when :area
      flag.message
        .gsub("under minimum", "en-dessous de la surface souhaitée")
        .gsub("over maximum", "au-dessus de la surface max")
        .gsub("wanted", "voulu")
    else
      flag.message
    end
  end

  def send_notification(telegram_id, message, url, image_url: nil)
    keyboard = Telegram::Bot::Types::InlineKeyboardMarkup.new(
      inline_keyboard: [
        [{ text: "Voir l'annonce →", url: }]
      ]
    )

    if image_url.present?
      Telegram.bot.api.send_photo(
        chat_id: telegram_id,
        photo: image_url,
        caption: message,
        parse_mode: "HTML",
        reply_markup: keyboard
      )
    else
      Telegram.bot.api.send_message(
        chat_id: telegram_id,
        text: message,
        parse_mode: "HTML",
        reply_markup: keyboard
      )
    end
  end
end
