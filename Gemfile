source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby "4.0.10"

gem "rails", "~> 8.1.0"

gem "bootsnap", require: false
gem "pg"
gem "puma"
gem "sprockets-rails"
gem "stimulus-rails"
gem "turbo-rails"

gem "acts_as_list"
gem "american_date"
gem "aws-sdk-s3", require: false
gem "cssbundling-rails"
gem "csv"
gem "devise"
gem "devise-two-factor", "~> 6.4" # Authenticator-app codes at sign-in
gem "doorkeeper", "~> 5.9" # OAuth authorization server for MCP clients (#323)
gem "font_awesome5_rails"
gem "friendly_id"
gem "image_processing", "~> 2.0"
gem "jsbundling-rails"
gem "madmin"
gem "mailgun-ruby"
gem "mcp", "~> 1.11"
gem "mission_control-jobs"
gem "name_of_person"
gem "nokogiri", ">= 1.13.4"
gem "noticed", "~> 2.0"
gem "pagy"
gem "phonelib"
gem "pretender"
gem "pundit"
gem "ransack"
gem "responders"
gem "rest-client"
# image_processing 2 no longer pulls this in. Active Storage loads it at boot and skips it when libvips is missing,
# as on CI, while Bundler requiring it would fail the boot there.
gem "ruby-vips", "~> 2.0", require: false
gem "scout_apm"
gem "scout_apm_logging"
gem "solid_cable"
gem "solid_queue"
gem "strip_attributes"

group :development, :test do
  gem "brakeman"
  gem "bundler-audit"
  gem "rspec-rails"
  gem "rubocop-rails"
  gem "rubocop-rspec"
end

group :development do
  gem "ffaker"
  gem "foreman"
  gem "web-console"
end

group :test do
  gem "capybara"
  gem "selenium-webdriver"
end

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[windows jruby]
