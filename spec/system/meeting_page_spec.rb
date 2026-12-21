require "rails_helper"

# Planning a meeting on its page (meetings/show): each change shows at once, with the section's status updated.
describe "A meeting's page", :js do
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: 10.days.from_now.to_date, meeting_type: :sacrament_meeting) }
  let(:page_id) { "##{ActionView::RecordIdentifier.dom_id(meeting, :page)}" }

  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meeting_path(meeting)
  end

  def submit_form
    find("form button[type='submit']").click
  end

  def open_menu(label)
    find("button[aria-label='#{label}']").click
  end

  # The section's heading row, whose title the browser shows in capitals, and its Edit or Add link if it has one.
  def have_section_heading(title, summary)
    have_css(".meeting-page-section-heading", text: /\A#{title}\s+#{summary}(\s+(Edit|Add))?\z/i)
  end

  it "adds a talk, closing the form and counting the speaker in the heading" do
    click_link "Add talk"
    fill_in "talk_speaker_name", with: "Smith, Jane"
    submit_form

    expect(page).to have_section_heading("Talks", "1 of 2 speakers")
    expect(find(page_id)).to have_text("Smith, Jane")
    expect(page).to have_no_field("talk_speaker_name")
    expect(page).to have_current_path(meeting_path(meeting))
  end

  it "shows a talk's errors in its form, without leaving the page" do
    click_link "Add talk"
    submit_form

    expect(page).to have_css("#error_explanation", text: "Speaker name can't be blank")
    expect(page).to have_current_path(meeting_path(meeting))
  end

  context "with a talk" do
    let!(:talk) { meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude") }

    before { visit meeting_path(meeting) }

    it "edits the talk from its menu" do
      open_menu("Talk actions for Smith, Jane")
      click_link "Edit"
      fill_in "talk_topic", with: "Faith", fill_options: { clear: :backspace }
      submit_form

      expect(find(page_id)).to have_text('"Faith"')
      expect(talk.reload.topic).to eq("Faith")
    end

    it "deletes the talk from its menu after asking" do
      open_menu("Talk actions for Smith, Jane")
      accept_confirm("Delete this talk?") { click_button "Delete" }

      expect(page).to have_section_heading("Talks", "0 of 2 speakers")
      expect(page).to have_text("No speakers yet")
      expect(Talk.exists?(talk.id)).to be(false)
    end
  end

  it "adds songs one after another, keeping the form open and counting the songs" do
    click_link "Add song"
    select "Opening Hymn", from: "song_song_type"
    fill_in "song_title", with: "The Spirit of God #2"
    submit_form

    expect(page).to have_section_heading("Music", "1 song")
    expect(page).to have_field("song_title", with: "")

    select "Closing Hymn", from: "song_song_type"
    fill_in "song_title", with: "God Be with You #152"
    submit_form

    expect(page).to have_section_heading("Music", "2 songs")
  end

  it "fills the program's roles in one form, counting them in the heading" do
    find("a[aria-label='Add program']").click
    fill_in "Presiding", with: "Example, Presider"
    fill_in "Organist", with: "Example, Organist"
    click_button "Save"

    expect(page).to have_section_heading("Program", "2 of 6 assigned")
    expect(page).to have_no_field("Presiding")
    expect(find(page_id)).to have_text("Example, Presider")
    expect(find(page_id)).to have_text("Example, Organist")
  end

  it "closes the program's form without saving on Cancel" do
    find("a[aria-label='Add program']").click
    fill_in "Presiding", with: "Example, Presider"
    click_link "Cancel"

    expect(page).to have_no_field("Presiding")
    expect(page).to have_section_heading("Program", "0 of 6 assigned")
    expect(meeting.reload.presider_name).to be_nil
  end

  it "edits the meeting from its menu and comes back to its page" do
    open_menu("Meeting actions")
    click_link "Edit meeting"
    select "Testimony Meeting", from: "meeting_meeting_type"
    submit_form

    expect(page).to have_current_path(meeting_path(meeting))
    expect(page).to have_css("h1", text: "Testimony meeting")
  end

  it "deletes the meeting from its menu and goes to the meetings list" do
    open_menu("Meeting actions")
    accept_confirm("Delete this meeting?") { click_button "Delete meeting" }

    expect(page).to have_current_path(meetings_path)
    expect(Meeting.exists?(meeting.id)).to be(false)
  end
end
