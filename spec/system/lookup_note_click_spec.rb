require "rails_helper"

# Leaving a speaker or song field looks up when the member last spoke, or when the ward last sang the song, and shows a
# note under the field. A leader who types a name and goes straight to Save leaves the field by pressing the mouse on
# Save. If the note appeared while the button was still down, it would push Save down a line, the release would land
# somewhere else, and nothing would save. The note waits until the button comes up.
describe "Saving a form while its lookup note is on its way", :js do
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }

  before do
    meeting.songs.create!(song_type: :closing_hymn, title: "Now Let Us Rejoice #3")
    login_as users(:sunny_bishopric), scope: :user
    visit meeting_path(meeting)
  end

  # Types as a leader does, firing no change event until the field loses focus. Capybara's fill_in fires one at once,
  # which would start the lookup before the mouse goes down.
  def type_into(field, text)
    find_field(field).send_keys(text)
  end

  # Presses the mouse on Save, waits for the lookup that pressing it starts, then lets go.
  def click_save_slowly
    press_near_top(find("form button[type='submit']"))
    wait_for_requests
    release_mouse
  end

  it "saves a talk when Save is pressed straight from the speaker field" do
    click_link "Add talk"
    type_into "talk_speaker_name", "Brown, Pat"

    click_save_slowly

    expect(page).to have_css("[data-controller=highlight]", text: "Brown, Pat")
    expect(meeting.talks.pluck(:speaker_name)).to eq(["Brown, Pat"])
  end

  it "saves the music when Save is pressed straight from a song field" do
    click_link "Edit"
    type_into "songs_opening_hymn_0", "Redeemer of Israel #6"

    click_save_slowly

    expect(page).to have_css("[data-controller=highlight]", text: "Redeemer of Israel #6")
    expect(meeting.songs.pluck(:title)).to contain_exactly("Redeemer of Israel #6", "Now Let Us Rejoice #3")
  end

  it "shows the note once the mouse comes up somewhere else" do
    click_link "Add talk"
    type_into "talk_speaker_name", "Brown, Pat"

    press_and_move(find("h1, h2", match: :first))
    wait_for_requests
    expect(page).to have_no_text("No record of this member")
    release_mouse

    expect(page).to have_text("No record of this member having spoken before this meeting")
  end
end
