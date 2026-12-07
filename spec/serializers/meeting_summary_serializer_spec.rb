require "rails_helper"

RSpec.describe ::MeetingSummarySerializer do
  let(:meeting) do
    ::Meeting.new(date: Date.new(2026, 11, 8), meeting_type: :sacrament_meeting, presider_name: "Bishop Young",
                  scheduler: users(:sunny_bishopric)).tap do |m|
      m.talks.build(position: 1, speaker_name: "Doe, Jane")
      m.songs.build(song_type: :opening_hymn, title: "Come, Follow Me #116")
    end
  end

  it "gives date, type, scheduler, speakers and songs" do
    expect(described_class.call(meeting))
      .to eq(date: Date.new(2026, 11, 8), meeting_type: "sacrament_meeting", scheduler: "Sunny Bishopric User",
             speakers: ["Doe, Jane"], songs: [{ song_type: "opening_hymn", title: "Come, Follow Me #116" }])
  end

  it "lists songs in program order and leaves the scheduler empty when unassigned" do
    meeting.scheduler = nil
    meeting.songs.build(song_type: :prelude, title: "Prelude music")

    summary = described_class.call(meeting)

    expect(summary[:scheduler]).to be_nil
    expect(summary[:songs].pluck(:song_type)).to eq(%w[prelude opening_hymn])
  end
end
