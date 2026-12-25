require "rails_helper"
require_relative "support/demo_ward"
require_relative "support/screenshot_helpers"

# Screenshots for docs/planning-meetings. Run with `bin/rake docs:screenshots SECTION=planning_meetings`.
describe "Help site screenshots: planning meetings", :docs_screenshots, :js, type: :system do
  include ScreenshotHelpers
  include ActionView::RecordIdentifier

  let(:section) { "planning-meetings" }
  let(:ward) { DemoWard.build }
  let(:next_week) { ward.meetings.fetch(0) }
  let(:week_after) { ward.meetings.fetch(1) }

  before do
    travel_to DemoWard::TODAY.in_time_zone.change(hour: 10)
    login_as ward.bishop, scope: :user
  end

  def scroll_list_to_top
    page.execute_script("document.querySelector('.meetings-list-rows').scrollTop = 0")
  end

  it "the meetings list, with the next meeting beside it" do
    desktop
    visit meetings_path
    expect(page).to have_css("#meeting_pane", text: "Price, Hannah")
    scroll_list_to_top
    shot(section, "meetings-list", from: "nav", to: "#meeting_pane")
  end

  it "the meetings list on a phone" do
    phone
    visit meetings_path
    expect(page).to have_css("#meetings", text: "No speakers yet")
    scroll_list_to_top
    shot(section, "meetings-list-phone", from: "nav", to: "##{dom_id(week_after)}")
  end

  it "the Music view of the list" do
    screen(1700, height: 1000)
    visit music_meetings_path
    expect(page).to have_text("The Spirit of God")
    shot(section, "music-view", from: "main", to: "main")
  end

  it "a meeting's page" do
    desktop(height: 1100)
    visit meeting_path(week_after)
    expect(page).to have_text("Nguyen, Andrew")
    shot(section, "meeting-page", from: "##{dom_id(week_after, :page)}")
  end

  it "the form for a new meeting" do
    desktop
    visit new_meeting_path
    expect(page).to have_button("Save")
    shot(section, "new-meeting", from: "main h1", to: "form")
  end

  it "adding a talk, with when the speaker last spoke" do
    desktop
    visit meeting_path(week_after)
    click_link "Add talk"
    fill_in "talk_speaker_name", with: "Okafor, Ada"
    find_field("talk_speaker_name").send_keys(:tab)
    expect(page).to have_css("#last_spoke_message", text: "Previously spoke", wait: 15)
    fill_in "talk_topic", with: "Hope"
    shot(section, "add-talk", from: "##{dom_id(week_after, :page)} [data-section-heading]", to: "form")
  end

  it "moving a talk to another Sunday" do
    desktop
    visit meeting_path(week_after)
    find("button[aria-label='Talk actions for Nguyen, Andrew']").click
    click_link "Move to another Sunday…"
    expect(page).to have_css("dialog[open]", text: "Move to another Sunday")
    shot(section, "move-talk", from: "dialog[open]", pad: 0)
  end

  def section_heading(title) = find("[data-section-heading]", text: /\A#{title}/i)

  # Types a song's title and waits for the note on when the ward last sang it, which replaces part of the form.
  def choose_song(field, title, note_id)
    fill_in field, with: title
    find_field(field).send_keys(:tab)
    expect(page).to have_css("##{note_id}", text: /sung|No record/, wait: 15)
  end

  it "the music form, with when each hymn was last sung" do
    tablet
    visit meeting_path(ward.meetings.fetch(2))
    find("a[aria-label='Add music']").click
    choose_song("Opening hymn", "How Firm a Foundation #85", "last_sung_opening_hymn_0")
    choose_song("Sacrament hymn", "In Humility, Our Savior #172", "last_sung_sacrament_hymn_0")
    choose_song("Closing hymn", "Come, Come, Ye Saints #30", "last_sung_closing_hymn_0")
    expect(page).to have_css("#last_sung_opening_hymn_0", text: "Previously sung")
    shot(section, "music-form", from: section_heading("Music"), to: find_button("Save"))
  end

  it "the contributors form" do
    tablet
    visit meeting_path(week_after)
    find("a[aria-label='Edit contributors']").click
    expect(page).to have_field("Opening prayer")
    shot(section, "contributors-form", from: section_heading("Contributors"), to: find_button("Save"))
  end
end
