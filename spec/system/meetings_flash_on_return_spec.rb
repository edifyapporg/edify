require "rails_helper"

# On the meetings list, the row of a meeting changed since the list was last viewed flashes pale blue and fades: on
# the way back after changing the meeting, or live, when someone else changes it while the list is open. Each row
# decides for itself (highlight_controller). On a phone, where the list and a meeting are pages of their own, so going
# back to the list is a way back.
describe "Changed meetings flashing on the meetings list", :js do
  include ActiveJob::TestHelper

  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.current + 7, meeting_type: :sacrament_meeting) }
  let(:other) { unit.meetings.create!(date: Date.current + 14, meeting_type: :sacrament_meeting) }

  before do
    page.current_window.resize_to(390, 844)
    login_as users(:sunny_bishopric), scope: :user
    meeting && other
    visit meetings_path
  end

  after { page.current_window.resize_to(1536, 1152) }

  def dom_id(record)
    ActionView::RecordIdentifier.dom_id(record)
  end

  # The flash is gone in half a second, so a row is checked for the fade that follows it.
  def have_flashed(record)
    have_css("##{dom_id(record)}.bg-highlight-faded")
  end

  context "when a talk was just added on the meeting's page" do
    before do
      find("##{dom_id(meeting)}").click
      click_link "Add talk"
      fill_in "talk_speaker_name", with: "Smith, Jane"
      find("form button[type='submit']").click
      # Waits for the saved talk to reach the page.
      find("[data-section-heading]", text: /Talks\s+1 of 2 speakers/i)
    end

    it "flashes only the meeting's row when going back by the page's link" do
      find("nav[aria-label='Meeting navigation'] a", text: "Meetings").click

      expect(page).to have_flashed(meeting)
      expect(page).to have_css("##{dom_id(meeting)}", text: "Jane S.")
      expect(page).not_to have_flashed(other)
    end

    it "flashes only the meeting's row when going back with the browser" do
      page.go_back

      expect(page).to have_flashed(meeting)
      expect(page).to have_css("##{dom_id(meeting)}", text: "Jane S.")
      expect(page).not_to have_flashed(other)
    end
  end

  it "flashes a row live when someone else changes its meeting while the list is open" do
    expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)

    perform_enqueued_jobs { other.talks.create!(speaker_name: "Lee, Ann") }

    expect(page).to have_css("##{dom_id(other)}", text: "Ann L.")
    expect(page).to have_flashed(other)
    expect(page).not_to have_flashed(meeting)
  end

  it "doesn't flash a change made more than five minutes ago" do
    meeting.update_column(:updated_at, 6.minutes.ago)
    users(:sunny_bishopric).update_column(:meetings_list_last_viewed_at, 10.minutes.ago)

    visit meetings_path

    expect(page).to have_css("##{dom_id(meeting)}[data-controller=highlight]")
    expect(page).to have_no_css("##{dom_id(meeting)}.bg-highlight-faded", wait: 2)
  end
end
