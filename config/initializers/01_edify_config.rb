class EdifyConfig
  def self.app_url
    ::ENV["APP_URL"] || "localhost:3000" # rubocop:disable Rails/EnvironmentVariableAccess
  end

  def self.cloudflare_turnstile_secret_key
    Rails.application.credentials.dig(:cloudflare, :turnstile, :secret_key)
  end

  def self.cloudflare_turnstile_site_key
    Rails.application.credentials.dig(:cloudflare, :turnstile, :site_key)
  end

  def self.cloudflare_turnstile_site_verify_url
    "https://challenges.cloudflare.com/turnstile/v0/siteverify"
  end

  def self.cloudflare_turnstile_js_url
    "https://challenges.cloudflare.com/turnstile/v0/api.js"
  end

  # The Handbook's main page, not a section: section numbers and anchors change without notice (#369).
  def self.general_handbook_url
    "https://www.churchofjesuschrist.org/study/manual/general-handbook"
  end

  # The command-line tool's documentation: install, log in and every command.
  def self.cli_readme_url
    "https://github.com/edifyapporg/edify-cli#readme"
  end

  # The help site for ward leaders, built from the docs folder and served by GitHub Pages.
  def self.docs_url
    "https://docs.edifyapp.org"
  end

  # The API's reference on the help site, for leaders writing their own scripts: endpoints, parameters, responses and
  # errors.
  def self.api_reference_url
    "#{docs_url}/connected-apps/api-reference/"
  end

  def self.email_sender_address
    "no-reply@#{app_url}"
  end

  # Where a user writes for help when they can't reach their own account, e.g. after someone else changed its email
  # address (#397). Unset in development; the emails that mention it fall back to the bishopric.
  def self.support_email_address
    ::ENV["SUPPORT_EMAIL_ADDRESS"].presence # rubocop:disable Rails/EnvironmentVariableAccess
  end

  def self.mailgun_api_key
    Rails.application.credentials.dig(:mailgun, :api_key)
  end

  def self.mailgun_domain
    Rails.application.credentials.dig(:mailgun, :domain)
  end

  def self.mailgun_webhook_signing_key
    Rails.application.credentials.dig(:mailgun, :webhook_signing_key)
  end

  def self.scout_apm_key
    Rails.application.credentials.dig(:scout, :agent_key)
  end

  def self.scout_apm_logs_ingest_key
    Rails.application.credentials.dig(:scout, :logs_ingest_key) || "test_key"
  end
end
