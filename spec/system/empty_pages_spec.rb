require "rails_helper"

describe "Adding the first item to an empty page", :js do
  let(:unit) { Unit.create!(name: "Fountain Valley Ward") }
  let(:user) { users(:new_unit) }

  before do
    user.update!(unit: unit, role: :bishopric)
    login_as user, scope: :user
  end

  it "replaces the Meetings message with the first meeting" do
    visit meetings_path
    click_link "Add your first meeting"
    click_button "Save"

    expect(page).to have_css("#meetings .meeting-summary")
    expect(page).to have_no_text("Plan each Sunday here")
  end

  it "replaces the Members message with the first member" do
    visit members_path
    expect(page).to have_link("Import Members")
    click_link "Add"
    fill_in "member_name", with: "Doe, Jane"
    fill_in "member_birth_year", with: "1980"
    select "Female", from: "member_gender"
    find("#new_member [type=submit]").click

    expect(page).to have_css("#members", text: "Doe, Jane")
    expect(page).to have_no_link("Import Members")
  end

  it "shows the Imports headings once an import is listed" do
    visit import_jobs_path
    expect(page).to have_text("Import your members by copying")
    expect(page).to have_no_css("th", text: "Status")

    # As a live update adds one started in another tab.
    page.execute_script("document.getElementById('import_jobs').insertAdjacentHTML('afterbegin', '<tr><td>1</td></tr>')")

    expect(page).to have_css("th", text: "Status")
    expect(page).to have_no_text("Import your members by copying")
  end
end
