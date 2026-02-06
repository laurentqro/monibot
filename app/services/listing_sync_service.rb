class ListingSyncService
  Result = Data.define(:new_count, :updated_count, :total_count)

  def initialize(scraper: CimScraper.new)
    @scraper = scraper
  end

  def sync
    scraped_listings = @scraper.scrape_all
    new_count = 0
    updated_count = 0

    scraped_listings.each do |listing_data|
      listing = Listing.find_or_initialize_by(external_id: listing_data[:external_id])

      was_new = listing.new_record?

      listing.assign_attributes(
        source: :scraped,
        visibility: :shared,
        transaction_type: listing_data[:transaction_type],
        property_type: listing_data[:property_type],
        district: listing_data[:district],
        rooms: listing_data[:rooms],
        price: listing_data[:price],
        area_sqm: listing_data[:area_sqm],
        bathrooms: listing_data[:bathrooms],
        has_parking: listing_data[:has_parking],
        furnished: listing_data[:furnished],
        mixed_use: listing_data[:mixed_use],
        url: listing_data[:url],
        agency_name: listing_data[:agency_name],
        image_url: listing_data[:image_url],
        synced_at: Time.current
      )

      if listing.save
        was_new ? new_count += 1 : updated_count += 1
      else
        Rails.logger.warn "[ListingSyncService] Failed to save listing #{listing_data[:external_id]}: #{listing.errors.full_messages.join(', ')}"
      end
    end

    Rails.logger.info "[ListingSyncService] Sync complete: #{new_count} new, #{updated_count} updated, #{scraped_listings.size} total"

    Result.new(new_count:, updated_count:, total_count: scraped_listings.size)
  end

  def incremental_sync
    known_ids = Listing.where(source: :scraped).pluck(:external_id).to_set
    scraped_listings = @scraper.scrape_all(known_external_ids: known_ids)

    new_count = 0
    updated_count = 0

    scraped_listings.each do |listing_data|
      next if known_ids.include?(listing_data[:external_id])

      listing = Listing.new(
        source: :scraped,
        visibility: :shared,
        **listing_data,
        synced_at: Time.current
      )

      if listing.save
        new_count += 1
      else
        Rails.logger.warn "[ListingSyncService] Failed to save listing #{listing_data[:external_id]}: #{listing.errors.full_messages.join(', ')}"
      end
    end

    Rails.logger.info "[ListingSyncService] Incremental sync: #{new_count} new listings"
    Result.new(new_count:, updated_count:, total_count: scraped_listings.size)
  end

  def sync_and_process_matches
    result = sync
    ProcessMatchesJob.perform_later if result.new_count > 0
    result
  end
end
