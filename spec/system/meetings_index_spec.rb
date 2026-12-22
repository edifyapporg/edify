require "rails_helper"

describe "Visit the meetings index" do
  let(:unit) { units(:sunny_hills) }
  let(:bishopric_user) { users(:sunny_bishopric) }
  let(:clerk_user) { users(:sunny_clerk) }
  let(:music_user) { users(:sunny_music) }
  let(:program_user) { users(:sunny_program) }
  let(:unassigned_user) { users(:unassigned) }
  let(:new_unit_user) { users(:new_unit) }

  context "when the user is a visitor" do
    it "does not permit access" do
      visit meetings_path
      expect(page).to have_current_path(new_user_session_path)
      expect(page).to have_content("You need to sign in or sign up before continuing")
    end
  end

  context "when the user is in a bishopric" do
    before { login_as bishopric_user, scope: :user }

    it "lists all meetings, each a link to its page, and offers to add one" do
      visit meetings_path
      verify_meetings_present
      verify_meeting_scheduling_tools_present
    end
  end

  context "when the user is a clerk" do
    before { login_as clerk_user, scope: :user }

    it "lists all meetings, each a link to its page, and offers to add one" do
      visit meetings_path
      verify_meetings_present
      verify_meeting_scheduling_tools_present
    end
  end

  context "when the user is a music person" do
    before { login_as music_user, scope: :user }

    it "lists all meetings, each a link to its page, and offers to add one" do
      visit meetings_path
      verify_meetings_present
      verify_meeting_scheduling_tools_present
    end
  end

  context "when the user is a program person" do
    before { login_as program_user, scope: :user }

    it "lists all meetings, each a link to its page, without offering to add one" do
      visit meetings_path
      verify_meetings_present
      verify_meeting_scheduling_tools_absent
    end
  end

  context "when the user is not assigned to a ward" do
    before { login_as unassigned_user, scope: :user }

    it "does not permit access" do
      visit meetings_path
      expect(page).to have_current_path(root_path)
      expect(page).to have_content("Not authorized")
    end
  end

  # Each meeting is a row that links to its page and names its speakers in short, with no editing controls in it.
  def verify_meetings_present
    expect(page).to have_text "Meetings"

    unit.meetings.each do |meeting|
      row = page.find("#meeting_#{meeting.id}")
      expect(row).to have_link(href: meeting_path(meeting))
      expect(row).to have_no_css("form, button")
      meeting.talks.each do |talk|
        expect(row).to have_text(talk.speaker_name.split(",").map(&:strip).then { "#{it.last} #{it.first[0]}." })
      end
    end
  end

  def verify_meeting_scheduling_tools_present
    expect(page).to have_link(href: new_meeting_path)
  end

  def verify_meeting_scheduling_tools_absent
    expect(page).to have_no_link(href: new_meeting_path)
  end
end
