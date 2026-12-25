require "rails_helper"
require_relative "support/demo_ward"
require_relative "support/screenshot_helpers"

# Screenshots for docs/connected-apps. Run with `bin/rake docs:screenshots SECTION=connected_apps`.
describe "Help site screenshots: connected apps", :docs_screenshots, :js, type: :system do
  include ScreenshotHelpers

  let(:section) { "connected-apps" }
  let(:ward) { DemoWard.build }
  let(:claude_id) { "https://claude.ai/oauth/mcp-client-metadata" }
  let(:claude_redirect) { "https://claude.ai/api/mcp/auth_callback" }

  before do
    travel_to DemoWard::TODAY.in_time_zone.change(hour: 10)
    login_as ward.bishop, scope: :user
    # The pages show the address leaders connect to, not the test server's.
    allow(::Oauth::McpResource).to receive(:url).and_return("https://www.edifyapp.org/mcp")
  end

  def client(name, uid, redirect_uri)
    ::OauthApplication.create!(name: name, uid: uid, redirect_uri: redirect_uri, confidential: false, scopes: "read",
                               metadata_fetched_at: Time.current)
  end

  def connect(application, scopes:, at:)
    ::OauthAccessToken.create!(application: application, resource_owner_id: ward.bishop.id, scopes: scopes,
                               expires_in: 1.hour.to_i, use_refresh_token: true, created_at: at)
  end

  it "the page asking whether to let an app in" do
    allow(::Oauth::ClientIdMetadataDocument::Fetcher).to receive(:call) do
      { client_id: claude_id, client_name: "Claude", redirect_uris: [claude_redirect] }.to_json
    end
    verifier = ::SecureRandom.urlsafe_base64(48)
    challenge = ::Base64.urlsafe_encode64(::Digest::SHA256.digest(verifier), padding: false)

    desktop
    visit oauth_authorization_path(client_id: claude_id, redirect_uri: claude_redirect, response_type: "code",
                                   state: "xyz", code_challenge: challenge, code_challenge_method: "S256",
                                   scope: "read write", resource: "https://www.edifyapp.org/mcp")
    expect(page).to have_text("Connect Claude to Edify?")
    shot(section, "allow-access", from: find("h4", text: "Connect Claude").ancestor(".card"))
  end

  it "the Connected Apps page" do
    connect(client("Claude", claude_id, claude_redirect), scopes: "read write", at: 2.days.ago)
    connect(client("ChatGPT", "https://chatgpt.com/oauth/mcp-client-metadata", "https://chatgpt.com/connector_platform_oauth_redirect"),
            scopes: "read", at: 9.days.ago)

    desktop
    visit settings_connected_apps_path
    expect(page).to have_css("#connected_apps", text: "ChatGPT")
    shot(section, "connected-apps", from: "main h2", to: find("h4", text: "Connected Apps").ancestor(".card"))
  end

  it "the form for a new API token" do
    desktop
    visit settings_api_tokens_path
    shot(section, "new-api-token", from: find("h4", text: "New API Token").ancestor(".card"))
  end

  it "the list of API tokens" do
    now = Time.current
    ward.bishop.api_tokens.create!(name: "Laptop CLI", scopes: %w[read write], expires_at: now + 90.days,
                                   created_at: now - 20.days, last_used_at: now - 1.day)
    ward.bishop.api_tokens.create!(name: "Hymn report script", scopes: %w[read], created_at: now - 60.days,
                                   last_used_at: now - 6.days)

    desktop(height: 3200)
    visit settings_api_tokens_path
    expect(page).to have_text("Hymn report script")
    shot(section, "api-tokens", from: find("h4", text: "Your API Tokens").ancestor(".card"))
  end
end
