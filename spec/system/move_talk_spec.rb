require "rails_helper"

# Moving a talk to another Sunday from the meeting page, and undoing it.
describe "Moving a talk to another Sunday", :js do
  let(:unit) { units(:sunny_hills) }
  let(:date) { 10.days.from_now.to_date }
  let!(:meeting) { unit.meetings.create!(date: date, meeting_type: :sacrament_meeting) }
  let!(:later) { unit.meetings.create!(date: date + 7, meeting_type: :sacrament_meeting) }
  let!(:talk) { meeting.talks.create!(speaker_name: "Smith, Jane") }
  let(:later_option) { ApplicationController.helpers.short_meeting_date(later.date) }

  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meeting_path(meeting)
    find("button[aria-label='Talk actions for Smith, Jane']").click
    click_link "Move to another Sunday…"
  end

  it "moves the talk to the meeting chosen, then puts it back with Undo" do
    within("dialog[open]") do
      expect(page).to have_text("Move to another Sunday")
      expect(page).to have_button(text: /#{later_option}.*Needs 2 speakers/m)
      click_button(text: /#{later_option}/)
    end

    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_text("No speakers yet")
    expect(talk.reload.meeting).to eq(later)

    within("[role=status]") do
      expect(page).to have_text("Moved Smith, Jane's talk to")
      click_button "Undo"
    end

    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}", text: "Smith, Jane")
    expect(talk.reload.meeting).to eq(meeting)
  end

  it "closes without moving the talk on Cancel" do
    within("dialog[open]") { click_button "Cancel" }

    expect(page).to have_no_css("dialog[open]")
    expect(talk.reload.meeting).to eq(meeting)
  end

  it "closes without moving the talk on Escape" do
    find("dialog[open]").send_keys(:escape)

    expect(page).to have_no_css("dialog[open]")
    expect(talk.reload.meeting).to eq(meeting)
  end

  it "opens again for the same talk after closing" do
    within("dialog[open]") { click_button "Cancel" }
    find("button[aria-label='Talk actions for Smith, Jane']").click
    click_link "Move to another Sunday…"

    expect(page).to have_css("dialog[open]", text: "Move to another Sunday")
  end
end
