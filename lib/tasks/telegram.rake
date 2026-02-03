namespace :telegram do
  desc "Set up Telegram webhook"
  task setup_webhook: :environment do
    url = ENV.fetch("WEBHOOK_URL") { raise "WEBHOOK_URL environment variable required" }
    webhook_url = "#{url}/telegram/webhook"

    response = Telegram.bot.set_webhook(url: webhook_url)

    if response["ok"]
      puts "✓ Webhook set to: #{webhook_url}"
    else
      puts "✗ Failed to set webhook: #{response.inspect}"
    end
  end

  desc "Get current webhook info"
  task webhook_info: :environment do
    response = Telegram.bot.get_webhook_info
    puts JSON.pretty_generate(response)
  end

  desc "Delete webhook (switch to polling mode)"
  task delete_webhook: :environment do
    response = Telegram.bot.delete_webhook
    puts response["ok"] ? "✓ Webhook deleted" : "✗ Failed: #{response.inspect}"
  end
end
