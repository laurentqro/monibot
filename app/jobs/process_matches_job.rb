class ProcessMatchesJob < ApplicationJob
  queue_as :default

  def perform
    Rails.logger.info "[ProcessMatchesJob] Processing matches for recent listings..."

    matching_service = MatchingService.new
    notifier = TelegramNotifier.new
    total_sent = 0

    # Find listings synced in the last hour that may have new matches
    recent_listings = Listing.where("synced_at > ?", 1.hour.ago)

    recent_listings.find_each do |listing|
      matches = matching_service.find_new_matches_for_listing(listing)
      sent = notifier.notify_matches(matches)
      total_sent += sent

      if sent > 0
        Rails.logger.info "[ProcessMatchesJob] Sent #{sent} notifications for listing #{listing.external_id}"
      end
    end

    Rails.logger.info "[ProcessMatchesJob] Complete: #{total_sent} notifications sent"
    total_sent
  end
end
