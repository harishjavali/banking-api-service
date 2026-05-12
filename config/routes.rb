Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      post "login",   to: "sessions#create"
      get  "balance", to: "balances#show"
      resources :deposits,    only: :create
      resources :withdrawals, only: :create
      resources :transfers,   only: :create
    end
  end
end
