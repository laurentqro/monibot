Rails.application.routes.draw do
  # Telegram webhook endpoint
  post "telegram/webhook" => "telegram_webhooks#create"

  # API for OpenClaw integration
  namespace :api do
    namespace :v1 do
      # Agent identification (no auth required)
      post "agents/identify", to: "agents#identify"

      # Buyers CRUD + matches
      resources :buyers, only: %i[index show create update destroy] do
        get :matches, on: :member
      end

      # Listings search + matches
      resources :listings, only: %i[index show] do
        get :matches, on: :member
        collection do
          get :stats
        end
      end
    end
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
