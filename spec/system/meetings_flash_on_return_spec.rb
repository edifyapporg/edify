require "rails_helper"

# Back on the meetings list after changing a meeting on its page, the meeting's row flashes pale blue and fades.
describe "The meetings list after changing a meeting", :js do
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.current + 7, meeting_type: :sacrament_meeting) }
  let(:other) { unit.meetings.create!(date: Date.current + 14, meeting_type: :sacrament_meeting) }

  before do
    login_as users(:sunny_bishopric), scope: :user
    meeting && other
    visit meetings_path
    find("##{dom_id(meeting)}").click
    click_link "Add talk"
    fill_in "talk_speaker_name", with: "Smith, Jane"
    find("form button[type='submit']").click
    # Waits for the saved talk to reach the page.
    find("[data-section-heading]", text: /Talks\s+1 of 2 speakers/i)
  end

  def dom_id(record)
    ActionView::RecordIdentifier.dom_id(record)
  end

  # The flash is gone in half a second, so the row is checked for the fade that follows it.
  def expect_only_the_meeting_flashed
    expect(page).to have_css("##{dom_id(meeting)}.bg-highlight-faded")
    expect(page).to have_css("##{dom_id(meeting)}", text: "Jane S.")
    expect(page).to have_no_css("##{dom_id(other)}[data-controller=highlight]")
  end

  it "flashes the meeting's row when going back by the page's link" do
    find("nav[aria-label='Meeting navigation'] a", text: "Meetings").click

    expect_only_the_meeting_flashed
  end

  it "flashes the meeting's row when going back with the browser" do
    page.go_back

    expect_only_the_meeting_flashed
  end
end
