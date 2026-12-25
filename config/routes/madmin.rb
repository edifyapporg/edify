# Below are the routes for madmin
namespace :madmin do
  resources :notes
  namespace :analytics do
    resources :email_events
  end
  resources :access_requests do
    member do
      put :approve
      put :reject
    end
  end
  resources :import_jobs
  namespace :noticed do
    resources :events
    resources :notifications
  end
  resources :units
  resources :meetings
  resources :talks
  resources :members
  resources :announcements
  resources :users
  namespace :active_storage do
    resources :blobs
  end
  namespace :active_storage do
    resources :variant_records
  end
  namespace :active_storage do
    resources :attachments
  end
  root to: "dashboard#show"
end
