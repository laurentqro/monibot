class SyncListingsJob < ApplicationJob
  queue_as :default

  def perform
    Rails.logger.info "[SyncListingsJob] Starting listing sync..."

    service = ListingSyncService.new
    result = service.sync

    Rails.logger.info "[SyncListingsJob] Sync complete: #{result.new_count} new, #{result.updated_count} updated"

    # Process matches for new listings
    if result.new_count > 0
      ProcessMatchesJob.perform_later
    end

    result
  end
end
