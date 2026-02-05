class SendMarketDigestJob < ApplicationJob
  queue_as :default

  def perform
    return if Listing.none?

    digest = MarketDigest.compute!
    message = MarketDigestFormatter.new.format(digest)

    Agent.approved.find_each do |agent|
      Telegram.bot.api.send_message(
        chat_id: agent.telegram_id,
        text: message,
        parse_mode: "HTML"
      )
    rescue => e
      Rails.logger.error "[SendMarketDigestJob] Failed to send to agent #{agent.id}: #{e.message}"
    end
  end
end
