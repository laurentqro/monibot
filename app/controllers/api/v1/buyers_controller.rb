# frozen_string_literal: true

module Api
  module V1
    class BuyersController < BaseController
      before_action :set_buyer, only: %i[show update destroy matches]

      # GET /api/v1/buyers
      def index
        buyers = current_agent.buyers.active.includes(:buyer_property_types, :buyer_districts)

        render json: buyers.map { |b| buyer_json(b) }
      end

      # GET /api/v1/buyers/:id
      def show
        render json: buyer_json(@buyer)
      end

      # POST /api/v1/buyers
      def create
        buyer = current_agent.buyers.build(buyer_params)

        if buyer.save
          update_property_types(buyer, params[:property_types])
          update_districts(buyer, params[:districts])

          render json: buyer_json(buyer.reload), status: :created
        else
          render json: { error: buyer.errors.full_messages.join(", ") }, status: :unprocessable_entity
        end
      end

      # PATCH /api/v1/buyers/:id
      def update
        if @buyer.update(buyer_params)
          update_property_types(@buyer, params[:property_types]) if params.key?(:property_types)
          update_districts(@buyer, params[:districts]) if params.key?(:districts)

          render json: buyer_json(@buyer.reload)
        else
          render json: { error: @buyer.errors.full_messages.join(", ") }, status: :unprocessable_entity
        end
      end

      # DELETE /api/v1/buyers/:id
      def destroy
        @buyer.destroy
        render json: { deleted: true, id: params[:id].to_i }
      end

      # GET /api/v1/buyers/:id/matches
      def matches
        listings = Listing.where(transaction_type: @buyer.transaction_type)
        listings = listings.recent if params[:recent] == "true"

        matches = []
        matching_service = MatchingService.new

        listings.find_each do |listing|
          result = matching_service.send(:matches?, @buyer, listing)
          next unless result[:matches]

          matches << {
            listing: listing_json(listing),
            flags: result[:flags].map { |f| { field: f.field, message: f.message } },
            already_notified: @buyer.notifications.exists?(listing_id: listing.id)
          }
        end

        render json: {
          buyer: { id: @buyer.id, name: @buyer.name },
          matches: matches,
          total: matches.size
        }
      end

      private

      def set_buyer
        @buyer = current_agent.buyers.find_by(id: params[:id])
        render json: { error: "Buyer not found" }, status: :not_found unless @buyer
      end

      def buyer_params
        params.permit(
          :name, :phone, :transaction_type,
          :rooms_min, :rooms_max,
          :price_min, :price_max,
          :area_min_sqm, :area_max_sqm,
          :parking_required, :furnished_required, :mixed_use_allowed,
          :active
        )
      end

      def update_property_types(buyer, types)
        return if types.nil?

        buyer.buyer_property_types.destroy_all
        Array(types).each do |type|
          buyer.buyer_property_types.create(property_type: type)
        end
      end

      def update_districts(buyer, districts)
        return if districts.nil?

        buyer.buyer_districts.destroy_all
        Array(districts).each do |district|
          buyer.buyer_districts.create(district: district)
        end
      end

      def buyer_json(buyer)
        {
          id: buyer.id,
          name: buyer.name,
          phone: buyer.phone,
          transaction_type: buyer.transaction_type,
          property_types: buyer.property_types,
          districts: buyer.districts,
          rooms_min: buyer.rooms_min,
          rooms_max: buyer.rooms_max,
          price_min: buyer.price_min,
          price_max: buyer.price_max,
          area_min_sqm: buyer.area_min_sqm,
          area_max_sqm: buyer.area_max_sqm,
          parking_required: buyer.parking_required,
          furnished_required: buyer.furnished_required,
          mixed_use_allowed: buyer.mixed_use_allowed,
          active: buyer.active,
          created_at: buyer.created_at.iso8601
        }
      end

      def listing_json(listing)
        {
          id: listing.id,
          external_id: listing.external_id,
          url: listing.url,
          transaction_type: listing.transaction_type,
          property_type: listing.property_type,
          district: listing.district,
          rooms: listing.rooms,
          price: listing.price,
          area_sqm: listing.area_sqm,
          has_parking: listing.has_parking,
          furnished: listing.furnished,
          mixed_use: listing.mixed_use,
          synced_at: listing.synced_at&.iso8601
        }
      end
    end
  end
end
