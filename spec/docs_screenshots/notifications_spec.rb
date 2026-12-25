require "rails_helper"
require_relative "support/demo_ward"
require_relative "support/screenshot_helpers"

# Screenshots for docs/notifications. Run with `bin/rake docs:screenshots SECTION=notifications`.
describe "Help site screenshots: notifications", :docs_screenshots, :js, type: :system do
  include ScreenshotHelpers

  let(:section) { "notifications" }
  let(:ward) { DemoWard.build }

  before do
    travel_to DemoWard::TODAY.in_time_zone.change(hour: 10)
    login_as ward.bishop, scope: :user
  end

  # Delivers a notice to the bishop as if it came at the given time, already read an hour later. Read any later, it
  # would flash as new.
  def notice(notification, at:)
    notification.deliver(ward.bishop)
    ward.bishop.notifications.order(:id).last.update!(created_at: at, read_at: at + 1.hour, seen_at: at + 1.hour)
  end

  it "the notices under the bell" do
    # The notices link to the site leaders use, not the test server.
    allow(::Rails.application.routes).to receive(:default_url_options).and_return(host: "www.edifyapp.org", protocol: "https")
    ward.bishop.notifications.destroy_all
    now = Time.current
    notice(::UnitAccessRequestNotification.with(user: ward.requester), at: now - 3.days)
    notice(::IncompleteMeetingNotification.with(meeting: ward.meetings.fetch(1)), at: now - 1.day)
    notice(::MissingMeetingsNotification.with(dates: [ward.sunday(5)]), at: now - 2.hours)

    desktop
    visit notifications_path
    expect(page).to have_text("has requested access")
    shot(section, "notices", from: "main h2", to: all(".card").last)
  end

  it "the switch for emails from Edify" do
    desktop
    visit settings_preferences_path
    shot(section, "email-switch", from: find("h4", text: "Notification Preferences").ancestor(".card"))
  end

  it "the Message menu on an upcoming talk" do
    desktop(height: 1000)
    # Found by name, since the talks around it share its date and come in no set order.
    visit talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "Price, Hannah" })
    talk = find(".card", text: "Price, Hannah")
    button = talk.find("button", text: "Message")
    # Placed by the page's styles rather than measured from the window, so the menu always opens below the button.
    page.execute_script("arguments[0].setAttribute('data-bs-display', 'static')", button)
    button.click
    menu = talk.find(".dropdown-menu", visible: true)
    shot(section, "message-menu", from: talk, to: menu)
  end
end
