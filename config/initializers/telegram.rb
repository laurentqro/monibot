require "telegram/bot"

module Telegram
  class << self
    attr_accessor :bot_token

    def bot
      @bot ||= Telegram::Bot::Client.new(bot_token)
    end
  end
end

Telegram.bot_token = Rails.application.credentials.dig(:telegram, :bot_token) || ENV["TELEGRAM_BOT_TOKEN"]
Rails.application.config.invite_code = Rails.application.credentials.dig(:telegram, :invite_code) || ENV["TELEGRAM_INVITE_CODE"]
