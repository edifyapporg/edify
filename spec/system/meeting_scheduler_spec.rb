require "rails_helper"

describe "A meeting card shows its scheduler" do
  let(:unit) { units(:sunny_hills) }
  let(:bishopric_user) { users(:sunny_bishopric) }
  let!(:assigned) do
    unit.meetings.create!(date: 7.days.from_now.to_date, meeting_type: :sacrament_meeting, scheduler: bishopric_user)
  end
  let!(:unassigned) { unit.meetings.create!(date: 14.days.from_now.to_date, meeting_type: :sacrament_meeting) }
  let!(:conference) { unit.meetings.create!(date: 21.days.from_now.to_date, meeting_type: :stake_conference) }

  before do
    login_as user, scope: :user
    visit meetings_path
  end

  context "when the user is in the bishopric" do
    let(:user) { bishopric_user }

    it "names the scheduler, and links the flag on an unassigned meeting to its edit form" do
      verify_scheduler_named
      verify_conference_not_flagged

      within("#meeting_#{unassigned.id}") { click_link "Unassigned" }

      expect(page).to have_select("meeting_scheduler_id")
    end
  end

  context "when the user is a clerk" do
    let(:user) { users(:sunny_clerk) }

    it "names the scheduler, and links the flag on an unassigned meeting" do
      verify_scheduler_named
      verify_conference_not_flagged

      expect(page.find("#meeting_#{unassigned.id}")).to have_link("Unassigned", href: edit_meeting_path(unassigned))
    end
  end

  context "when the user is a music person" do
    let(:user) { users(:sunny_music) }

    it "names the scheduler, and flags an unassigned meeting without a link" do
      verify_scheduler_named
      verify_conference_not_flagged

      card = page.find("#meeting_#{unassigned.id}")
      expect(card).to have_text("Scheduled by Unassigned")
      expect(card).to have_no_link("Unassigned")
    end
  end

  def verify_scheduler_named
    expect(page.find("#meeting_#{assigned.id}")).to have_text("Scheduled by #{bishopric_user.name}")
    expect(page.find("#meeting_#{unassigned.id}")).to have_text("Scheduled by Unassigned")
  end

  def verify_conference_not_flagged
    expect(page.find("#meeting_#{conference.id}")).to have_no_text("Unassigned")
  end
end
