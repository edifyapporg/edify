require "rails_helper"

# Dragging a talk to a new place on a meeting's page, by its handle (drag_controller): the talk is lifted as a card,
# its landing place shows as a dashed slot, and it flashes once dropped in a new place.
describe "Dragging a talk on a meeting's page", :js do
  let(:meeting) { units(:sunny_hills).meetings.create!(date: Date.current + 7, meeting_type: :sacrament_meeting) }
  let(:first) { meeting.talks.create!(speaker_name: "Smith, Jane") }
  let(:second) { meeting.talks.create!(speaker_name: "Lee, Ann") }

  before do
    login_as users(:sunny_bishopric), scope: :user
    first && second
    # Long enough ago that opening the page doesn't flash them.
    meeting.talks.update_all(updated_at: 1.minute.ago)
    visit meeting_path(meeting)
  end

  def actions = page.driver.browser.action

  def handle(talk) = find("[data-id='#{talk.id}'] .handle").native

  def speakers = meeting.talks.reload.order(:position).pluck(:speaker_name)

  it "lifts the talk as a card over a slot where it will land, and flashes it once dropped in its new place" do
    actions.click_and_hold(handle(first)).move_by(0, 10).move_by(0, 40).perform

    expect(page).to have_css("body > .drag-card", text: "Smith, Jane")
    expect(page).to have_css("[data-id='#{first.id}'].drag-slot")

    actions.release.perform

    expect(page).to have_no_css(".drag-card")
    expect(page).to have_css("[data-id='#{first.id}'] > div.bg-primary-subtle, [data-id='#{first.id}'] > div.bg-highlight-faded")
    expect(page).to have_no_css(".drag-slot")
    expect(speakers).to eq(["Lee, Ann", "Smith, Jane"])
  end

  it "doesn't flash a talk dropped back in its own place" do
    actions.click_and_hold(handle(first)).move_by(0, 10).move_by(0, -10).release.perform

    expect(page).to have_no_css(".drag-card")
    expect(page).to have_no_css("[data-id='#{first.id}'] > div.bg-primary-subtle")
    expect(page).to have_no_css("[data-id='#{first.id}'] > div.bg-highlight-faded")
    expect(speakers).to eq(["Smith, Jane", "Lee, Ann"])
  end
end
