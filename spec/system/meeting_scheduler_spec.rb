require "rails_helper"

describe "A meeting's row on the meetings list shows its scheduler" do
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

    it "names the scheduler, flags an unassigned meeting, and says who plans a conference" do
      expect(row(assigned)).to have_text("Scheduler: #{bishopric_user.name}")
      expect(row(unassigned)).to have_text("Scheduler Unassigned")
      expect(row(unassigned).find("[role=img]", match: :first)["aria-label"]).to eq("Needs attention")
      expect(row(conference)).to have_text("Planned by the stake")
      expect(row(conference)).to have_no_text("Unassigned")
    end

    it "marks the meetings the user schedules with a blue edge" do
      expect(row(assigned)[:class].split).to include("mine")
      expect(row(unassigned)[:class].split).not_to include("mine")
    end
  end

  context "when the user is a music person" do
    let(:user) { users(:sunny_music) }

    it "flags an unassigned meeting the same way" do
      expect(row(unassigned)).to have_text("Scheduler Unassigned")
    end
  end

  def row(meeting)
    page.find("#meeting_#{meeting.id}")
  end
end
