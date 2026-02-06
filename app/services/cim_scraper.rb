class CimScraper
  BASE_URL = "https://www.chambre-immobiliere-monaco.mc"
  RATE_LIMIT_SECONDS = 2.0

  class Error < StandardError; end

  def initialize
    @http = HTTPX.plugin(:retries).with(timeout: { operation_timeout: 30 })
    @last_request_at = nil
  end

  def scrape_sales(known_external_ids: nil)
    scrape_listings("/en/sales/grid", :sale, known_external_ids:)
  end

  def scrape_rentals(known_external_ids: nil)
    scrape_listings("/en/rentals/grid", :rental, known_external_ids:)
  end

  def scrape_all(known_external_ids: nil)
    scrape_sales(known_external_ids:) + scrape_rentals(known_external_ids:)
  end

  private

  def scrape_listings(base_path, transaction_type, known_external_ids: nil)
    listings = []
    page = 1

    loop do
      # Pagination is path-based: /en/sales/grid, /en/sales/grid/2, /en/sales/grid/3
      path = page == 1 ? base_path : "#{base_path}/#{page}"
      url = "#{BASE_URL}#{path}"
      html = fetch_with_rate_limit(url)
      break if html.nil?

      doc = Nokogiri::HTML(html)
      page_listings = parse_listing_cards(doc, transaction_type)

      break if page_listings.empty?

      listings.concat(page_listings)
      Rails.logger.info "[CimScraper] Page #{page}: found #{page_listings.size} listings"

      # Incremental mode: stop when entire page contains only known listings
      if known_external_ids && page_listings.all? { |l| known_external_ids.include?(l[:external_id]) }
        Rails.logger.info "[CimScraper] Incremental: all listings on page #{page} already known, stopping"
        break
      end

      page += 1

      # Safety limit to avoid infinite loops
      break if page > 100
    end

    Rails.logger.info "[CimScraper] Total #{transaction_type} listings: #{listings.size}"
    listings
  end

  def fetch_with_rate_limit(url)
    if @last_request_at
      elapsed = Time.current - @last_request_at
      sleep_time = RATE_LIMIT_SECONDS - elapsed + rand(0.1..0.5)
      sleep(sleep_time) if sleep_time > 0
    end

    @last_request_at = Time.current

    response = @http.get(url)

    unless response.status == 200
      Rails.logger.warn "[CimScraper] HTTP #{response.status} for #{url}"
      return nil
    end

    response.body.to_s
  rescue => e
    Rails.logger.error "[CimScraper] Error fetching #{url}: #{e.message}"
    nil
  end

  def parse_listing_cards(doc, transaction_type)
    # Articles are inside div.results.grid
    articles = doc.css("div.results.grid article[data-id]")

    articles.filter_map do |article|
      parse_single_card(article, transaction_type)
    rescue => e
      Rails.logger.warn "[CimScraper] Error parsing card: #{e.message}"
      nil
    end
  end

  def parse_single_card(article, transaction_type)
    external_id = article["data-id"]
    return nil if external_id.blank?

    link = article.at_css("a[href*='/property/']")
    return nil if link.nil?

    url = link["href"]
    url = "#{BASE_URL}#{url}" unless url.start_with?("http")

    # Title is in h3 or img alt
    title_el = article.at_css("h3")
    title = title_el&.text&.strip || article.at_css("img")&.[]("alt") || ""

    text_content = article.text

    {
      external_id: "#{transaction_type}_#{external_id}",
      transaction_type: transaction_type,
      url: url,
      property_type: extract_property_type(title, url),
      district: extract_district(article),
      price: extract_price(article),
      rooms: extract_rooms(article),
      area_sqm: extract_area(article),
      bathrooms: extract_bathrooms(article),
      has_parking: extract_parking(text_content),
      furnished: extract_furnished(text_content),
      mixed_use: extract_mixed_use(text_content),
      agency_name: extract_agency_name(article),
      image_url: extract_image_url(article)
    }
  end

  def extract_property_type(title, url)
    title_lower = title.downcase
    url_lower = url.downcase

    case
    when title_lower.include?("villa") then "villa"
    when title_lower.include?("penthouse") then "penthouse"
    when title_lower.include?("duplex") then "duplex"
    when title_lower.include?("studio") then "studio"
    when url_lower.include?("/commercial/") then "commercial"
    else "apartment"
    end
  end

  def extract_district(article)
    # District is in p.lieu element
    lieu = article.at_css("p.lieu")
    return "Unknown" unless lieu

    text = lieu.text.strip

    # Common Monaco districts
    districts = [
      "Fontvieille", "Condamine", "Monte-Carlo", "Larvotto",
      "Carré d'or", "Moneghetti", "Jardin Exotique", "Port",
      "La Rousse", "Saint Roman"
    ]

    districts.find { |d| text.include?(d) } || text.split(" - ").first || "Unknown"
  end

  def extract_price(article)
    # Price is in p.prix element
    prix = article.at_css("p.prix")
    return nil unless prix

    text = prix.text.strip
    # Extract just the numbers from "11 900 000 €"
    price_str = text.gsub(/[^\d]/, "")
    price_str.to_i if price_str.present?
  end

  def extract_rooms(article)
    # Look for room count near bedroom icon (src contains 'chambres')
    img = article.at_css("img[src*='chambres']")
    if img
      # Room count is in the parent span
      parent = img.parent
      text = parent&.text || ""
      match = text.match(/(\d+)/)
      return match[1].to_i if match
    end

    # Fallback: look for patterns like "2 rooms" or "T3"
    text = article.text
    if (match = text.match(/(\d+)\s*(?:rooms?|pièces?)/i))
      return match[1].to_i
    end
    if (match = text.match(/T(\d+)/i))
      return match[1].to_i
    end

    nil
  end

  def extract_bathrooms(article)
    img = article.at_css("img[src*='bain']")
    if img
      parent = img.parent
      text = parent&.text || ""
      match = text.match(/(\d+)/)
      return match[1].to_i if match
    end
    nil
  end

  def extract_area(article)
    # Look for area near surface icon (src contains 'surface')
    img = article.at_css("img[src*='surface']")
    if img
      parent = img.parent
      text = parent&.text || ""
      match = text.match(/(\d+)\s*(?:sqm|m²|m2)/i)
      return match[1].to_i if match
    end

    # Fallback: look for area pattern in text
    text = article.text
    if (match = text.match(/(\d+)\s*(?:sqm|m²|m2)/i))
      return match[1].to_i
    end

    nil
  end

  def extract_parking(text)
    text.downcase.include?("parking") || text.downcase.include?("garage")
  end

  def extract_furnished(text)
    text.downcase.include?("furnished") || text.downcase.include?("meublé")
  end

  def extract_mixed_use(text)
    text.downcase.include?("mixed use") || text.downcase.include?("usage mixte")
  end

  def extract_image_url(article)
    img = article.at_css("div.head img")
    return nil unless img && img["src"].present?
    src = img["src"]
    src.start_with?("http") ? src : "#{BASE_URL}#{src}"
  end

  def extract_agency_name(article)
    article.xpath(".//comment()").each do |comment|
      if (match = comment.text.match(/alt="([^"]+)"/))
        return match[1]
      end
    end
    nil
  end
end
