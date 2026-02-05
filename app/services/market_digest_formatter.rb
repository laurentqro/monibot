class MarketDigestFormatter
  def format(digest)
    data = digest.data
    lines = []

    lines << header(digest.computed_at, data["total_active"])
    lines << ""
    lines << price_per_sqm_section(data["price_per_sqm_by_district"])
    lines << ""
    lines << velocity_section(data["new_listings_velocity"])
    lines << ""
    lines << supply_section(data["supply_by_segment"])
    lines << ""
    lines << rental_yield_section(data["rental_yield"])
    lines << ""
    lines << "🔔 Bon courage pour la semaine !"

    lines.join("\n")
  end

  private

  def header(computed_at, total_active)
    date = computed_at.strftime("%-d %B %Y")
    [
      "📊 <b>Digest Hebdomadaire du Marché</b>",
      "Semaine du #{date}",
      "#{number_with_delimiter(total_active)} biens actifs sur le marché"
    ].join("\n")
  end

  def price_per_sqm_section(prices)
    lines = [ "💰 <b>Prix moyen au m² (ventes)</b>" ]

    if prices.empty?
      lines << "  Aucune donnée disponible"
    else
      prices.each do |district, price|
        lines << "  #{district}: #{number_with_delimiter(price)} €/m²"
      end
    end

    lines.join("\n")
  end

  def velocity_section(velocity)
    sale = velocity["sale"] || 0
    rental = velocity["rental"] || 0
    total = sale + rental

    lines = [ "🆕 <b>Nouveaux biens cette semaine</b>" ]

    if total == 0
      lines << "  Aucun nouveau bien"
    else
      lines << "  #{total} nouveaux biens"
      lines << "  • Ventes: #{sale}"
      lines << "  • Locations: #{rental}"
    end

    lines.join("\n")
  end

  def supply_section(supply)
    lines = [ "📉 <b>Offre par quartier</b>" ]

    if supply.empty?
      lines << "  Aucune donnée disponible"
    else
      supply.each do |district, types|
        total = types.values.sum
        breakdown = types.sort_by { |_, c| -c }.map { |t, c| "#{c} #{t}" }.join(", ")
        lines << "  #{district} (#{total}): #{breakdown}"
      end
    end

    lines.join("\n")
  end

  def rental_yield_section(yields)
    residential = yields["residential"] || {}
    commercial = yields["commercial"] || {}

    lines = [ "📈 <b>Rendement locatif brut estimé</b>" ]

    if residential.empty? && commercial.empty?
      lines << "  Aucune donnée disponible"
    else
      unless residential.empty?
        lines << "  <b>Résidentiel:</b>"
        residential.each { |district, pct| lines << "    #{district}: #{pct}%" }
      end
      unless commercial.empty?
        lines << "  <b>Commercial:</b>"
        commercial.each { |district, pct| lines << "    #{district}: #{pct}%" }
      end
    end

    lines.join("\n")
  end

  def number_with_delimiter(number)
    number.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\\1 ').reverse
  end
end
