require "rails_helper"
require_relative "support/demo_ward"
require_relative "support/screenshot_helpers"

# Screenshots for docs/getting-started. Run with `bin/rake docs:screenshots SECTION=getting_started`.
describe "Help site screenshots: getting started", :docs_screenshots, :js, type: :system do
  include ScreenshotHelpers
  include ActionView::RecordIdentifier

  let(:section) { "getting-started" }
  let(:ward) { DemoWard.build }

  before { travel_to DemoWard::TODAY.in_time_zone.change(hour: 10) }

  def heading(text) = find("h3", text: text)

  context "with no one signed in" do
    it "the sign-up form" do
      desktop
      visit new_user_registration_path
      fill_in "Full name", with: "Emily Carter"
      fill_in "Email address", with: "emily.carter@example.com"
      fill_in "Password", with: "correct horse battery"
      fill_in "Confirm password", with: "correct horse battery"
      shot(section, "sign-up", from: "main h1", to: find_button("Sign up"))
    end
  end

  context "when signed in without a ward" do
    before { login_as DemoWard.newcomer, scope: :user }

    it "the choice between setting up a ward and joining one" do
      desktop
      visit onboard_path
      shot(section, "assign-ward", from: "main h2", to: find("p", text: "Not sure which?"))
    end

    it "the form for setting up a ward" do
      desktop
      visit new_unit_path
      fill_in "Ward name", with: "Cedar Hills 2nd Ward"
      shot(section, "new-ward", from: "main h2", to: "main .card")
    end

    it "the form for asking to join a ward" do
      desktop
      ward
      visit new_access_request_path
      fill_in "Ward name", with: "Maple Grove Ward"
      shot(section, "request-access", from: "main h2", to: "main .card")
    end
  end

  it "the checklist on a new ward's home page" do
    unit = Unit.create!(name: "Cedar Hills 2nd Ward")
    login_as User.create!(first_name: "Daniel", last_name: "Hughes", email: "daniel.hughes@example.com",
                          password: "password", confirmed_at: DemoWard::TODAY - 1, role: :bishopric, unit: unit,
                          announcements_last_read_at: DemoWard::TODAY + 1), scope: :user
    Noticed::Notification.update_all(read_at: Time.current, seen_at: Time.current)
    desktop
    visit root_path
    expect(page).to have_text("Finish setting up your ward")
    shot(section, "setup-checklist", from: "nav", to: "section[aria-labelledby='setup_checklist_title']")
  end

  context "when signed in as the bishop" do
    before { login_as ward.bishop, scope: :user }

    it "a request to join on the All Users page" do
      desktop(height: 1900)
      visit users_path
      shot(section, "access-requests", from: heading("Access Requests"), to: "#access_requests")
    end

    it "reviewing a request, with a role chosen" do
      desktop(height: 1200)
      visit review_access_request_path(ward.access_request)
      select "Music", from: "role"
      expect(page).to have_css("#music", visible: :visible)
      shot(section, "review-request", from: "main h2", to: "main .card.border-success", pad: 6)
    end

    it "the ward's users and their roles" do
      desktop(height: 1900)
      visit users_path
      shot(section, "users", from: heading("Other Users"), to: "#users")
    end

    it "the form for importing members" do
      desktop(height: 2000)
      visit new_import_job_path
      find("label[for='import_job_kind_individuals']").click
      fill_in "Individuals tab", with: DemoWard::LCR_EXCERPT
      shot(section, "import-form", from: find("legend", text: "Which tab did you copy?"), to: find_button("Import"))
    end

    it "the ward's imports" do
      desktop
      visit import_jobs_path
      expect(page).to have_css("#import_jobs tr", count: 4)
      shot(section, "imports", from: "main h2", to: "table")
    end

    it "an import where two rows couldn't be saved" do
      desktop(height: 1300)
      visit import_job_path(ward.imports.last)
      shot(section, "import-problems", from: "main h2", to: "#import_problems")
    end
  end
end
