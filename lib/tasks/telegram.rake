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

  desc "Send a test notification with dummy data to verify alert formatting"
  task test_notification: :environment do
    chat_id = ENV.fetch("TELEGRAM_CHAT_ID") { raise "TELEGRAM_CHAT_ID environment variable required" }

    agent = Agent.new(name: "Pierre Dupont", telegram_id: chat_id)

    buyer = Buyer.new(
      name: "Marie Laurent",
      agent: agent,
      transaction_type: :sale,
      price_min: 2_000_000,
      price_max: 4_500_000,
      rooms_min: 3,
      rooms_max: 5,
      area_min_sqm: 80,
      area_max_sqm: 150,
      parking_required: true,
      furnished_required: true,
      phone: "+377 98 06 12 34"
    )

    listing = Listing.new(
      external_id: "TEST-0000",
      transaction_type: :sale,
      property_type: "appartement",
      district: "Monte-Carlo",
      agency_name: "Monaco Properties",
      price: 4_650_000,
      rooms: 4,
      area_sqm: 120,
      bathrooms: 2,
      has_parking: true,
      furnished: true,
      url: "https://chambre-immobiliere-monaco.mc/annonce/test-0000"
    )

    flags = [
      MatchingService::Flag.new(field: :price, message: "150000 € over maximum (max 4500000 €)"),
      MatchingService::Flag.new(field: :area, message: "10 m² under minimum (wanted 130+ m²)")
    ]

    notifier = TelegramNotifier.new
    message = notifier.send(:format_notification, buyer, listing, flags)
    notifier.send(:send_notification, chat_id, message, listing.url)

    puts "✓ Test notification sent to chat #{chat_id}"
  rescue Telegram::Bot::Exceptions::ResponseError => e
    puts "✗ Telegram API error: #{e.message}"
  rescue => e
    puts "✗ Failed: #{e.message}\n#{e.backtrace.first(5).join("\n")}"
  end
end
