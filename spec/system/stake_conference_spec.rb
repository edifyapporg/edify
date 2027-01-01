require "rails_helper"

describe "Recording the ward's part in a stake conference on its page", :js do
  let(:unit) { units(:sunny_hills) }
  let!(:conference) { unit.meetings.create!(date: 7.days.from_now.to_date, meeting_type: :stake_conference) }

  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meeting_path(conference)
  end

  it "adds a speaker and a hymn, and keeps both on the page" do
    click_link "Add talk"
    fill_in "talk_speaker_name", with: "Bartell, Randal"
    click_button "Save"

    expect(page).to have_css("[data-section-heading]", text: /talks\s*1 speaker/i)
    expect(page).to have_text("Bartell, Randal")

    within("section[aria-label=Music]") { click_link "Add" }
    fill_in "songs_opening_hymn_0", with: "2"
    click_button "Save"

    expect(page).to have_css("[data-section-heading]", text: /music\s*1 song/i)
    expect(page).to have_text("The Spirit of God #2")
    expect(page).to have_text("Bartell, Randal")
  end
end
