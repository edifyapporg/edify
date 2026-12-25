require "rails_helper"
require_relative "support/demo_ward"
require_relative "support/screenshot_helpers"

# Screenshots for docs/members. Run with `bin/rake docs:screenshots SECTION=members`.
describe "Help site screenshots: members", :docs_screenshots, :js, type: :system do
  include ScreenshotHelpers
  include ActionView::RecordIdentifier

  let(:section) { "members" }
  let(:ward) { DemoWard.build }

  before do
    travel_to DemoWard::TODAY.in_time_zone.change(hour: 10)
    login_as ward.bishop, scope: :user
  end

  def member(name) = ward.unit.members.find_by!(name: name)

  it "the members list, with a new member, a moved one and the duplicates notice" do
    desktop(height: 1500)
    visit members_path
    expect(page).to have_text("1 possible duplicate found")
    shot(section, "members-list", from: "main h2", to: "##{dom_id(member('Baker, Lucy'))}")
  end

  it "a member's page, with invitations paused, notes and talks" do
    desktop(height: 1700)
    visit member_path(member("Nguyen, Linh"))
    expect(page).to have_text("Invitations paused until")
    shot(section, "member-page", from: "main h2", to: find("h4", text: "Talks").ancestor(".card"))
  end

  it "reviewing a possible duplicate" do
    desktop
    visit members_possible_duplicates_path
    expect(page).to have_text("Sato, Mei Tanaka")
    shot(section, "possible-duplicates", from: "main h2", to: find_button("Not a duplicate").ancestor(".card"))
  end

  it "the Talks page, showing only unmatched talks" do
    desktop
    visit talks_path(q: { member_id_null: true })
    expect(page).to have_text("Whitaker, Gordon")
    shot(section, "talks-unmatched", from: find("main h2").ancestor(".row"), to: all(".card").last)
  end
end
