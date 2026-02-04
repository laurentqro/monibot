# frozen_string_literal: true

module Api
  module V1
    class ListingsController < BaseController
      # GET /api/v1/listings
      def index
        listings = Listing.all

        # Filters
        listings = listings.where(transaction_type: params[:transaction_type]) if params[:transaction_type].present?
        listings = listings.where(property_type: params[:property_type]) if params[:property_type].present?
        listings = listings.where(district: params[:district]) if params[:district].present?
        listings = listings.where("rooms >= ?", params[:rooms_min]) if params[:rooms_min].present?
        listings = listings.where("rooms <= ?", params[:rooms_max]) if params[:rooms_max].present?
        listings = listings.where("price >= ?", params[:price_min]) if params[:price_min].present?
        listings = listings.where("price <= ?", params[:price_max]) if params[:price_max].present?
        listings = listings.where("area_sqm >= ?", params[:area_min]) if params[:area_min].present?
        listings = listings.where(has_parking: true) if params[:parking] == "true"
        listings = listings.where(furnished: true) if params[:furnished] == "true"
        listings = listings.recent if params[:recent] == "true"

        # Ordering
        listings = listings.order(synced_at: :desc)

        # Pagination
        limit = [ params.fetch(:limit, 20).to_i, 100 ].min
        offset = params.fetch(:offset, 0).to_i
        total = listings.count

        listings = listings.limit(limit).offset(offset)

        render json: {
          listings: listings.map { |l| listing_json(l) },
          total: total,
          limit: limit,
          offset: offset
        }
      end

      # GET /api/v1/listings/:id
      def show
        listing = Listing.find_by(id: params[:id]) || Listing.find_by(external_id: params[:id])

        if listing
          render json: listing_json(listing)
        else
          render json: { error: "Listing not found" }, status: :not_found
        end
      end

      # GET /api/v1/listings/stats
      def stats
        render json: {
          total: Listing.count,
          by_transaction_type: {
            sale: Listing.sale.count,
            rental: Listing.rental.count
          },
          by_district: Listing.group(:district).count,
          by_property_type: Listing.group(:property_type).count,
          recent_24h: Listing.recent.count,
          price_ranges: {
            sale: price_stats(Listing.sale),
            rental: price_stats(Listing.rental)
          },
          last_sync: Listing.maximum(:synced_at)&.iso8601
        }
      end

      # GET /api/v1/listings/:id/matches
      def matches
        listing = Listing.find_by(id: params[:id]) || Listing.find_by(external_id: params[:id])

        unless listing
          return render json: { error: "Listing not found" }, status: :not_found
        end

        matching_service = MatchingService.new
        matches = matching_service.find_matches_for_listing(listing)

        render json: {
          listing: listing_json(listing),
          matches: matches.map do |match|
            {
              buyer: {
                id: match.buyer.id,
                name: match.buyer.name,
                phone: match.buyer.phone
              },
              flags: match.flags.map { |f| { field: f.field, message: f.message } },
              already_notified: Notification.exists?(buyer: match.buyer, listing: listing)
            }
          end,
          total: matches.size
        }
      end

      private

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
          price_formatted: format_price(listing.price),
          area_sqm: listing.area_sqm,
          has_parking: listing.has_parking,
          furnished: listing.furnished,
          mixed_use: listing.mixed_use,
          source: listing.source,
          synced_at: listing.synced_at&.iso8601
        }
      end

      def format_price(price)
        return nil unless price

        if price >= 1_000_000
          "#{(price / 1_000_000.0).round(2)} M €"
        elsif price >= 1_000
          "#{(price / 1_000.0).round(0)} K €"
        else
          "#{price} €"
        end
      end

      def price_stats(scope)
        prices = scope.where.not(price: nil).pluck(:price)
        return {} if prices.empty?

        {
          min: prices.min,
          max: prices.max,
          avg: (prices.sum / prices.size.to_f).round(0),
          median: prices.sort[prices.size / 2]
        }
      end
    end
  end
end
