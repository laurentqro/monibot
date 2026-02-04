# frozen_string_literal: true

module Api
  module V1
    class BaseController < ActionController::API
      before_action :authenticate_agent!

      private

      # OpenClaw passes the telegram_id in the X-Telegram-ID header
      def authenticate_agent!
        telegram_id = request.headers["X-Telegram-ID"]

        if telegram_id.blank?
          render json: { error: "Missing X-Telegram-ID header" }, status: :unauthorized
          return
        end

        @current_agent = Agent.find_by(telegram_id: telegram_id)

        unless @current_agent
          render json: { error: "Agent not found" }, status: :unauthorized
        end
      end

      def current_agent
        @current_agent
      end
    end
  end
end
