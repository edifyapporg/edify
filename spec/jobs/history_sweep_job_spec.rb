require "rails_helper"

RSpec.describe HistorySweepJob, type: :job do
  let(:meeting) { units(:sunny_hills).meetings.create!(date: "2030-01-06", meeting_type: :sacrament_meeting) }

  def version_from(time)
    meeting.versions.create!(event: "update", created_at: time)
  end

  it "deletes only the history older than three years" do
    old = version_from(3.years.ago - 1.day)
    recent = version_from(3.years.ago + 1.day)

    described_class.new.perform

    expect(PaperTrail::Version).not_to exist(old.id)
    expect(PaperTrail::Version).to exist(recent.id)
  end

  it "deletes old history of a meeting that no longer exists" do
    old = version_from(4.years.ago)
    meeting.destroy!

    described_class.new.perform

    expect(PaperTrail::Version).not_to exist(old.id)
    expect(PaperTrail::Version.where(item_type: "Meeting", item_id: meeting.id, event: "destroy")).to exist
  end
end
