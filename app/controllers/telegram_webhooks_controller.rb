class TelegramWebhooksController < ApplicationController
  skip_forgery_protection

  def create
    bot_controller = BotController.new
    update = Telegram::Bot::Types::Update.new(webhook_params.to_h)
    bot_controller.handle_update(update)

    head :ok
  rescue => e
    Rails.logger.error "[TelegramWebhook] Error: #{e.message}\n#{e.backtrace.first(5).join("\n")}"
    head :ok # Always return 200 to Telegram
  end

  private

  def webhook_params
    params.permit!
  end
end
