# frozen_string_literal: true

module Api
  module V1
    class AgentsController < ActionController::API
      # POST /api/v1/agents/identify
      # Creates or finds an agent by telegram_id (called by OpenClaw on first contact)
      def identify
        telegram_id = params[:telegram_id]
        name = params[:name]

        if telegram_id.blank?
          return render json: { error: "telegram_id is required" }, status: :unprocessable_entity
        end

        agent = Agent.find_or_initialize_by(telegram_id: telegram_id)
        agent.name = name if name.present?
        agent.name ||= "Agent #{telegram_id}"

        if agent.save
          render json: {
            id: agent.id,
            telegram_id: agent.telegram_id,
            name: agent.name,
            locale: agent.locale,
            created: agent.previously_new_record?
          }, status: agent.previously_new_record? ? :created : :ok
        else
          render json: { error: agent.errors.full_messages.join(", ") }, status: :unprocessable_entity
        end
      end
    end
  end
end
