require "rails_helper"

# A song or talk that is added or changed while a meeting's page is open flashes there, whoever changed it
# (changed_rows_controller). Changes made elsewhere are made directly, and their broadcast is run so the page hears it.
describe "Songs and talks flashing on a meeting's page", :js do
  include ActiveJob::TestHelper

  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }
  let!(:song) { meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }
  let!(:talks) { ["Smith, Jane", "Lee, Ann", "Jones, Sam"].map { meeting.talks.create!(speaker_name: it) } }

  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meeting_path(meeting)
    wait_for_listening
  end

  def wait_for_listening
    expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
  end

  def change_elsewhere(&)
    perform_enqueued_jobs(&)
  end

  # The flash is gone in half a second, so a row is checked for the fade that follows it.
  def flashed_rows
    page.all("[data-row].bg-highlight-faded").pluck("data-row")
  end

  # Waits for the first flash to fade, by which time any other row flashed with it has too.
  def expect_flashed(*records)
    expect(page).to have_css("[data-row].bg-highlight-faded")
    expect(flashed_rows).to match_array(records.map { ActionView::RecordIdentifier.dom_id(it) })
  end

  # Longer than the flash lasts before it fades.
  def expect_no_flash
    expect(page).to have_no_css("[data-row].bg-primary-subtle, [data-row].bg-highlight-faded", wait: 0)
    sleep 0.8
    expect(flashed_rows).to be_empty
  end

  it "flashes nothing when the page opens, even just after a change" do
    expect(page).to have_text("The Spirit of God #2")
    expect_no_flash
  end

  it "flashes a song added elsewhere" do
    added = nil
    change_elsewhere { added = meeting.songs.create!(song_type: :closing_hymn, title: "Now Let Us Rejoice #3") }

    expect_flashed(added)
  end

  it "keeps a song's flash inside its row, clear of the row above" do
    meeting.songs.create!(song_type: :closing_hymn, title: "Now Let Us Rejoice #3")
    visit meeting_path(meeting)

    first, second = page.all("[data-row^=song]", count: 2).map { it.native.rect }

    # To the pixel, as the browser places rows at fractions of one.
    expect(second.y).to be_within(1).of(first.y + first.height)
  end

  it "flashes a song replaced elsewhere" do
    change_elsewhere { song.update!(title: "Now Let Us Rejoice #3") }

    expect_flashed(song)
    expect(page).to have_text("Now Let Us Rejoice #3")
  end

  it "flashes a talk added elsewhere" do
    added = nil
    change_elsewhere { added = meeting.talks.create!(speaker_name: "Brown, Pat") }

    expect_flashed(added)
  end

  it "flashes only the talk moved when the talks are reordered elsewhere" do
    change_elsewhere { talks.last.reload.insert_at(1) }

    expect_flashed(talks.last)
    expect(page).to have_css("[data-row]", text: "Jones, Sam")
  end

  it "flashes none of the talks that shift when one is removed elsewhere" do
    change_elsewhere { talks.first.reload.destroy! }

    expect(page).to have_no_text("Smith, Jane")
    expect_no_flash
  end

  it "flashes a talk the viewer adds on the page" do
    click_link "Add talk"
    fill_in "talk_speaker_name", with: "Brown, Pat"
    find("form button[type='submit']").click

    expect(page).to have_css("[data-row]", text: "Brown, Pat")
    expect_flashed(meeting.talks.find_by!(speaker_name: "Brown, Pat"))
  end

  it "flashes nothing when the music form is cancelled, and only the song changed when it's saved" do
    other = meeting.songs.create!(song_type: :closing_hymn, title: "Now Let Us Rejoice #3")
    visit meeting_path(meeting)
    find("a[aria-label='Edit music']").click
    click_link "Cancel"
    expect(page).to have_css("[data-row]", text: "Now Let Us Rejoice #3")
    expect_no_flash

    find("a[aria-label='Edit music']").click
    find_field(with: "Now Let Us Rejoice #3").set("Redeemer of Israel #6")
    find("form button[type='submit']").click

    expect(page).to have_css("[data-row]", text: "Redeemer of Israel #6")
    expect_flashed(other)
  end

  it "flashes what changed while the page was disconnected, however long ago" do
    ActionCable.server.connections.each { it.close(reason: "server_restart", reconnect: true) }
    50.times { ActionCable.server.connections.empty? ? break : sleep(0.1) }
    change_elsewhere { song.update!(title: "Now Let Us Rejoice #3", updated_at: 20.minutes.ago) }
    # Coming back to a page makes Action Cable reconnect at once.
    page.execute_script("document.dispatchEvent(new Event('visibilitychange', { bubbles: true }))")

    expect_flashed(song)
  end

  it "flashes a change to the meeting open beside the meetings list" do
    visit meetings_path
    wait_for_listening
    expect(page).to have_css("#meeting_pane [data-row]", text: "The Spirit of God #2")

    change_elsewhere { song.update!(title: "Now Let Us Rejoice #3") }

    expect_flashed(song)
  end

  it "flashes nothing on coming back to a meeting that changed in the meantime" do
    other = unit.meetings.create!(date: Date.new(2027, 2, 7), meeting_type: :sacrament_meeting)
    page.execute_script("Turbo.visit('#{meeting_path(other)}')")
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(other, :page)}")
    song.update!(title: "Now Let Us Rejoice #3")

    page.execute_script("Turbo.visit('#{meeting_path(meeting)}')")

    expect(page).to have_css("[data-row]", text: "Now Let Us Rejoice #3")
    expect_no_flash
  end

  it "flashes a dragged talk once, not again at the next refresh" do
    handle = find("[data-id='#{talks.last.id}'] .handle").native
    page.driver.browser.action.click_and_hold(handle).move_by(0, -10).move_by(0, -40).release.perform
    expect_flashed(talks.last)
    page.execute_script("document.querySelectorAll('.bg-highlight-faded').forEach(e => e.classList.remove('bg-highlight-faded'))")

    change_elsewhere { song.update!(title: "Now Let Us Rejoice #3") }

    expect_flashed(song)
  end
end
