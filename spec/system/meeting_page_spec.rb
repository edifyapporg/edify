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
    have_css("[data-section-heading]", text: /\A#{title}\s+#{summary}(\s+(Edit|Add))?\z/i)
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

  # A speaker linked to a member with an email address has a button to email a reminder, beside the talk's actions menu.
  # The width is emulated, since Chrome's window can't be made as narrow as a phone.
  [390, 992].each do |width|
    it "keeps the email button beside the talk's menu, and the topics in line, on a screen #{width} px wide" do
      emailed = meeting.talks.create!(speaker_name: "Predovic, Mohamed", topic: "Faith")
      other = meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude")
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 844,
                                                                            deviceScaleFactor: 1, mobile: false)
      visit meeting_path(meeting)

      email = find("a[aria-label$='a reminder']").native.rect
      menu = find("button[aria-label='Talk actions for #{emailed.speaker_name}']").native.rect
      expect(email.x + email.width).to be_between(menu.x - 10, menu.x)
      expect(email.y + (email.height / 2)).to be_within(1).of(menu.y + (menu.height / 2))

      widths = [emailed, other].map { |talk| find("[data-id='#{talk.id}'] .row").native.rect.width }
      expect(widths.uniq.size).to eq(1)
    ensure
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    end
  end

  # The name's column takes more of the row where the list sits beside the meeting (992 px) and leaves the row less room.
  [768, 992, 1200].each do |width|
    it "keeps a long speaker name on one line on a screen #{width} px wide" do
      members(:predovic_mohamed).update!(name: "Robinson, Mackenzie")
      talk = meeting.talks.create!(speaker_name: "Robinson, Mackenzie", topic: "Finding peace through the Savior")
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 844,
                                                                            deviceScaleFactor: 1, mobile: false)
      visit meeting_path(meeting)

      name = find("[data-id='#{talk.id}'] .fw-medium", text: "Robinson, Mackenzie")
      expect(name).to have_css("a[aria-label='Visit member page']")
      lines = name.evaluate_script("this.clientHeight / parseFloat(getComputedStyle(this).lineHeight)")
      expect(lines).to be_within(0.2).of(1)
    ensure
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    end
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

  it "fills the music in one form, adding a second song of a type, and counts the songs in the heading" do
    find("a[aria-label='Add music']").click
    fill_in "Opening hymn", with: "The Spirit of God #2"
    expect(page).to have_no_field("Musical number")
    click_button "+ Musical number"
    expect(page).to have_no_button("+ Musical number")
    fill_in "Musical number", with: "Solo one"
    expect(page).to have_css("#last_sung_opening_hymn_0", text: "Previously sung")
    find("button[aria-label='Another musical number']").click
    find_all("input[name='songs[musical_number][]']").last.fill_in(with: "Solo two")
    click_button "Save"

    expect(page).to have_section_heading("Music", "3 songs")
    expect(page).to have_no_field("Opening hymn")
    expect(find(page_id)).to have_text("Solo two")
    expect(meeting.songs.reload.map(&:title)).to eq(["The Spirit of God #2", "Solo one", "Solo two"])
  end

  it "closes the music's form without saving on Escape" do
    find("a[aria-label='Add music']").click
    fill_in "Opening hymn", with: "The Spirit of God #2"
    find_field("Opening hymn").send_keys(:escape)

    expect(page).to have_no_field("Opening hymn")
    expect(page).to have_section_heading("Music", "None yet \\(3 hymns needed\\)")
    expect(meeting.songs.reload).to be_empty
  end

  it "fills the contributors in one form, counting them in the heading" do
    find("a[aria-label='Add contributors']").click
    fill_in "Presiding", with: "Example, Presider"
    fill_in "Organist", with: "Example, Organist"
    click_button "Save"

    expect(page).to have_section_heading("Contributors", "2 of 6 assigned")
    expect(page).to have_no_field("Presiding")
    expect(find(page_id)).to have_text("Example, Presider")
    expect(find(page_id)).to have_text("Example, Organist")
  end

  it "closes the contributors' form without saving on Cancel" do
    find("a[aria-label='Add contributors']").click
    fill_in "Presiding", with: "Example, Presider"
    click_link "Cancel"

    expect(page).to have_no_field("Presiding")
    expect(page).to have_section_heading("Contributors", "0 of 6 assigned")
    expect(meeting.reload.presider_name).to be_nil
  end

  it "edits the meeting in place of its heading, moving it to a new date" do
    later = unit.meetings.create!(date: 24.days.from_now.to_date, meeting_type: :sacrament_meeting)
    new_date = 31.days.from_now.to_date

    open_menu("Meeting actions")
    click_link "Edit meeting"
    expect(page).to have_css("h1", text: "Edit meeting")
    expect(page).to have_css("[data-section-heading]", text: /talks/i)
    fill_in "meeting_date", with: new_date.strftime("%m/%d/%Y")
    select "Testimony Meeting", from: "meeting_meeting_type"
    submit_form

    expect(page).to have_css("h1", text: "Testimony meeting")
    expect(page).to have_text(I18n.l(new_date, format: :weekday_and_full_date))
    expect(page).to have_link(href: meeting_path(later), text: I18n.l(later.date, format: :day_and_month))
    expect(page).to have_current_path(meeting_path(meeting))
    expect(meeting.reload.date).to eq(new_date)
  end

  it "shows the meeting's errors in place of its heading" do
    open_menu("Meeting actions")
    click_link "Edit meeting"
    fill_in "meeting_date", with: ""
    submit_form

    expect(page).to have_css("[role=alert]", text: "Date can't be blank")
    expect(page).to have_current_path(meeting_path(meeting))
  end

  it "puts the heading back without saving on Escape" do
    open_menu("Meeting actions")
    click_link "Edit meeting"
    select "Testimony Meeting", from: "meeting_meeting_type"
    find_field("meeting_meeting_type").send_keys(:escape)

    expect(page).to have_css("h1", text: "Sacrament meeting")
    expect(page).to have_no_field("meeting_meeting_type")
    expect(meeting.reload).to be_sacrament_meeting
  end

  it "deletes the meeting from its menu and goes to the meetings list" do
    open_menu("Meeting actions")
    accept_confirm("Delete this meeting?") { click_button "Delete meeting" }

    expect(page).to have_current_path(meetings_path)
    expect(Meeting.exists?(meeting.id)).to be(false)
  end
end
