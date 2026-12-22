require "rails_helper"

# Leaving a page while a form opened in place holds changes asks first, so what was typed isn't lost without a word.
describe "Leaving a page with unsaved changes", :js do
  let(:unit) { units(:sunny_hills) }
  let(:date) { 10.days.from_now.to_date }
  let!(:meeting) { unit.meetings.create!(date: date, meeting_type: :sacrament_meeting) }
  let!(:later) { unit.meetings.create!(date: date + 7, meeting_type: :sacrament_meeting) }
  let(:message) { "You have unsaved changes. Leave this page and discard them?" }

  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meeting_path(meeting)
    find("a[aria-label='Add program']").click
  end

  def go_to_later_meeting
    find("a[href='#{meeting_path(later)}']").click
  end

  it "stays, keeping what was typed, when the viewer chooses not to leave" do
    fill_in "Presiding", with: "Example, Presider"

    dismiss_confirm(message) { go_to_later_meeting }

    expect(page).to have_current_path(meeting_path(meeting))
    expect(page).to have_field("Presiding", with: "Example, Presider")
  end

  it "leaves when the viewer confirms" do
    fill_in "Presiding", with: "Example, Presider"

    accept_confirm(message) { go_to_later_meeting }

    expect(page).to have_current_path(meeting_path(later))
  end

  it "leaves without asking when the open form is unchanged" do
    expect(page).to have_field("Presiding")

    go_to_later_meeting

    expect(page).to have_current_path(meeting_path(later))
  end

  it "leaves without asking once the changes are cancelled" do
    fill_in "Presiding", with: "Example, Presider"
    click_link "Cancel"
    expect(page).to have_no_field("Presiding")

    go_to_later_meeting

    expect(page).to have_current_path(meeting_path(later))
  end

  it "leaves without asking from an unchanged form whose type picker opened on its first choice" do
    visit meetings_path
    within("#meeting_#{meeting.id}") do
      click_button "Music"
      click_link "Add song"
    end
    expect(page).to have_select("song_song_type", selected: "Opening Hymn")

    within(".navbar") { click_link "Talks" }

    expect(page).to have_current_path(talks_path)
  end
end
