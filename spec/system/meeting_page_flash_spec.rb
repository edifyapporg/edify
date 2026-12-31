require "rails_helper"

# A song, talk or contributor added or changed while a meeting's page is open flashes there, whoever changed it
# (highlight_controller). Changes made elsewhere are made directly, and their broadcast is run so the page hears it.
describe "Changes flashing on a meeting's page", :js do
  include ActiveJob::TestHelper

  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }
  let!(:song) { meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }
  let!(:closing_song) { meeting.songs.create!(song_type: :closing_hymn, title: "Now Let Us Rejoice #3") }
  let!(:talks) { ["Smith, Jane", "Lee, Ann", "Jones, Sam"].map { meeting.talks.create!(speaker_name: it) } }

  before do
    # Long enough ago that opening the page doesn't flash them.
    meeting.songs.update_all(updated_at: 1.minute.ago)
    meeting.talks.update_all(updated_at: 1.minute.ago)
    meeting.versions.update_all(created_at: 2.minutes.ago)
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

  # The flash is gone in half a second, so a row is checked for the fade that follows it. Any other row flashed with it
  # has faded too by then.
  def expect_flashed(*texts)
    expect(page).to have_css("#{rows}.bg-highlight-faded")
    expect(page.all("#{rows}.bg-highlight-faded").map(&:text)).to match_array(texts.map { include(it) })
  end

  # Saves the form with Enter in the field just filled. Clicking Save instead races the field's lookup (when the speaker
  # last spoke, or when the ward last sang the song), which starts as the field loses focus: if the lookup's note lands
  # between the mouse's press and release, it pushes the button down a line, the release misses it, and nothing saves.
  def save_from(field)
    field.send_keys(:enter)
  end

  # Waits longer than the flash lasts before it fades.
  def expect_no_flash
    sleep 0.8
    expect(page).to have_no_css("#{rows}.bg-highlight-faded", wait: 0)
  end

  def rows
    "##{ActionView::RecordIdentifier.dom_id(meeting, :page)} [data-controller=highlight]"
  end

  it "flashes nothing when the page opens later" do
    expect(page).to have_css(rows, count: 11)
    expect_no_flash
  end

  it "flashes a song added elsewhere" do
    change_elsewhere { meeting.songs.create!(song_type: :sacrament_hymn, title: "I Stand All Amazed #193") }

    expect_flashed("I Stand All Amazed #193")
  end

  it "flashes a song replaced elsewhere" do
    change_elsewhere { song.update!(title: "Redeemer of Israel #6") }

    expect_flashed("Redeemer of Israel #6")
  end

  it "keeps a song's flash inside its row, clear of the row above" do
    first, second = [song, closing_song].map { rect_of(find("##{ActionView::RecordIdentifier.dom_id(it)}")) }

    # To the pixel, as the browser places rows at fractions of one.
    expect(second.y).to be_within(1).of(first.y + first.height)
  end

  it "flashes a talk added elsewhere" do
    change_elsewhere { meeting.talks.create!(speaker_name: "Brown, Pat") }

    expect_flashed("Brown, Pat")
  end

  it "flashes only the talk moved when the talks are reordered elsewhere" do
    change_elsewhere { talks.last.reload.insert_at(1) }

    expect_flashed("Jones, Sam")
    expect(page).to have_text(/Jones, Sam.*Smith, Jane.*Lee, Ann/m)
  end

  it "flashes none of the talks that shift when one is removed elsewhere" do
    change_elsewhere { talks.first.reload.destroy! }

    expect(page).to have_no_css(rows, text: "Smith, Jane")
    expect_no_flash
  end

  it "flashes a talk the viewer adds on the page" do
    click_link "Add talk"
    fill_in "talk_speaker_name", with: "Brown, Pat"
    save_from(find_field("talk_speaker_name"))

    expect_flashed("Brown, Pat")
  end

  it "flashes only the song the viewer changes in the music form" do
    find("a[aria-label='Edit music']").click
    field = find_field(with: "Now Let Us Rejoice #3")
    field.set("Redeemer of Israel #6")
    save_from(field)

    expect_flashed("Redeemer of Israel #6")
  end

  it "flashes only the contributors changed elsewhere" do
    change_elsewhere { meeting.update!(presider_name: "Smith, John", organist_name: "Park, Joy") }

    expect_flashed("Smith, John", "Park, Joy")
  end

  it "flashes a contributor cleared elsewhere" do
    change_elsewhere { meeting.update!(presider_name: "Smith, John") }
    expect_flashed("Smith, John")
    change_elsewhere { meeting.update!(presider_name: nil) }

    expect(page).to have_css("#{rows}.bg-primary-subtle", text: "Not assigned")
  end

  it "flashes no contributor when the meeting's type changes elsewhere" do
    change_elsewhere { meeting.update!(meeting_type: :testimony_meeting) }

    expect(page).to have_css("h1", text: "Testimony meeting")
    expect_no_flash
  end

  it "flashes once the contributor the viewer changes in the contributors form" do
    find("a[aria-label='Add contributors']").click
    field = find_field("Organist")
    field.set("Park, Joy")
    save_from(field)
    expect_flashed("Park, Joy")

    # Another change refreshes the page while the first is still recent.
    change_elsewhere { meeting.songs.create!(song_type: :sacrament_hymn, title: "I Stand All Amazed #193") }
    expect(page).to have_css("#{rows}.bg-primary-subtle", text: "I Stand All Amazed #193")
    expect(page).to have_no_css("#{rows}.bg-primary-subtle", text: "Park, Joy", wait: 0)
  end
end
