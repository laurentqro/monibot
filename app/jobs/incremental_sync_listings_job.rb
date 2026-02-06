class IncrementalSyncListingsJob < ApplicationJob
  queue_as :default

  def perform
    Rails.logger.info "[IncrementalSyncListingsJob] Starting incremental sync..."

    service = ListingSyncService.new
    result = service.incremental_sync

    Rails.logger.info "[IncrementalSyncListingsJob] Done: #{result.new_count} new listings"

    ProcessMatchesJob.perform_later if result.new_count > 0

    result
  end
end
