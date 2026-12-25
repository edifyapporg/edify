require "rails_helper"
require_relative "support/demo_ward"
require_relative "support/screenshot_helpers"

# Screenshots for docs/account.md. Run with `bin/rake docs:screenshots SECTION=account`.
describe "Help site screenshots: account", :docs_screenshots, :js, type: :system do
  include ScreenshotHelpers

  let(:section) { "account" }
  let(:ward) { DemoWard.build }

  before do
    travel_to DemoWard::TODAY.in_time_zone.change(hour: 10)
    login_as ward.bishop, scope: :user
  end

  it "Settings, with your name" do
    desktop
    visit settings_preferences_path
    shot(section, "settings", from: "main h2", to: find("h4", text: "Notification Preferences").ancestor(".card"))
  end

  it "the Password page, with an email change waiting to be confirmed" do
    ward.bishop.update_columns(unconfirmed_email: "dan.hughes@example.com")
    desktop(height: 1300)
    visit settings_password_path
    expect(page).to have_text("Waiting for you to confirm")
    shot(section, "password", from: "main h2", to: find_button("Deactivate my account"))
  end
end
