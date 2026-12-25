Rails.application.routes.draw do
  # 200 once the app has booted, 500 if it raises, with no sign-in: for uptime monitors and for checking Puma directly
  # (see OPERATIONS.md). Production leaves it out of the logs (config.silence_healthcheck_path).
  get "up", to: "rails/health#show", as: :rails_health_check

  draw :madmin

  authenticate :user, ->(u) { u.admin? } do
    mount MissionControl::Jobs::Engine, at: "/jobs"
  end

  devise_for :users, controllers: {
    confirmations: "users/confirmations",
    passwords: "users/passwords",
    registrations: "users/registrations",
    sessions: "users/sessions",
  }

  devise_scope :user do
    get "users/sign_in/code", to: "users/sign_in_codes#new", as: :new_user_sign_in_code
    post "users/sign_in/code", to: "users/sign_in_codes#create", as: :user_sign_in_code
  end

  resources :access_requests, only: [:new, :create, :destroy] do
    get :review, on: :member
    put :approve, on: :member
    put :reject, on: :member
  end

  resources :announcements, only: [:index]
  resources :import_jobs, only: [:index, :show, :new, :create, :destroy]

  namespace :members do
    resources :possible_duplicates, only: [:index] do
      collection do
        get :summary
        put :merge
        post :dismiss
      end
    end
  end

  resources :meetings do
    member do
      get :edit_contributors
      patch :update_contributors
      get :edit_music
      patch :update_music
    end
    collection do
      get :music
      patch :list_viewed
    end
    resources :talks, except: :index do
      patch :move, on: :member
      patch :reschedule, on: :member
      get :destinations, on: :member
    end
  end

  resources :members do
    patch :moved_filter, on: :collection
    resources :notes
  end

  resources :notifications, only: [:index]
  resources :talks, only: [:index]

  resource :unit, only: [:new, :create] do
    get :song_last_sung
    get :speaker_last_spoke
  end

  resources :users, only: [:index, :show, :edit, :update, :destroy]

  namespace :settings do
    get :preferences
    get :avatar
    get :password
    put :update
    put :remove_avatar
    put :cancel_email_change

    resources :api_tokens, only: [:index, :create] do
      patch :revoke, on: :member
    end
    resources :connected_apps, only: [:index, :destroy]
  end

  namespace :api, defaults: { format: :json } do
    namespace :v1 do # rubocop:disable Naming/VariableNumber
      get "meetings", to: "meetings#index"
      post "meetings", to: "meetings#create"
      get "hymns", to: "hymns#index"
      get "members", to: "members#index"
      post "members/pause", to: "members#pause"
      get "meetings/:date", to: "meetings#show", as: :meeting
      patch "meetings/:date", to: "meetings#update"
      delete "meetings/:date", to: "meetings#destroy"
      post "meetings/:date/talks", to: "talks#create", as: :meeting_talks
      patch "meetings/:date/talks/:position", to: "talks#update", as: :meeting_talk
      post "meetings/:date/talks/:position/move", to: "talks#move", as: :move_meeting_talk
      delete "meetings/:date/talks/:position", to: "talks#destroy"
      put "meetings/:date/songs", to: "songs#update", as: :meeting_songs
      get "songs/recent", to: "songs#recent"
      get "speakers/stale", to: "speakers#stale"
      get "talks", to: "talks#index"

      match "*unmatched", to: "base#route_not_found", via: :all
    end
  end

  match "/mcp", to: "mcp#handle", via: [:get, :post, :delete]

  # OAuth sign-in for MCP clients such as Claude (#323): authorize, token and revoke. Clients register through Client
  # ID Metadata Documents, so Doorkeeper's application management pages are not used.
  use_doorkeeper do
    skip_controllers :applications, :authorized_applications, :token_info
    controllers authorizations: "oauth/authorizations", tokens: "oauth/tokens"
  end
  get "/.well-known/oauth-authorization-server", to: "oauth/metadata#show", as: :oauth_authorization_server_metadata
  get "/.well-known/oauth-protected-resource/mcp", to: "oauth/protected_resource_metadata#show",
                                                   as: :mcp_protected_resource_metadata
  get "/.well-known/oauth-protected-resource", to: "oauth/protected_resource_metadata#show"

  namespace :webhooks do
    resources :mailgun_events, only: [:create]
  end

  root to: "home#index"
  get "/privacy", to: "home#privacy"
  get "/terms", to: "home#terms"
  get "/onboard", to: "onboard#start"
  post "impersonate/start/:id", to: "impersonate#start", as: "impersonate_start"
  post "impersonate/stop", to: "impersonate#stop", as: "impersonate_stop"
end
