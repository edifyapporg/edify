require "rails_helper"

RSpec.describe ::MeetingSerializer do
  let(:meeting) do
    ::Meeting.new(date: Date.new(2026, 11, 8), meeting_type: :sacrament_meeting, presider_name: "Bishop Young",
                  scheduler: users(:sunny_bishopric)).tap do |m|
      m.talks.build(position: 1, speaker_name: "Doe, Jane")
      m.songs.build(song_type: :opening_hymn, title: "Come, Follow Me #116")
    end
  end

  it "gives date, type, the scheduler's name, contributors, talks and songs" do
    result = described_class.call(meeting)

    expect(result.keys).to eq(%i[date meeting_type scheduler contributors talks songs])
    expect(result[:scheduler]).to eq("Sunny Bishopric User")
    expect(result[:contributors]).to eq(presider: "Bishop Young", conductor: nil, chorister: nil, organist: nil,
                                        opening_prayer: nil, closing_prayer: nil)
    expect(result[:talks]).to eq([{ position: 1, speaker: "Doe, Jane", purpose: nil, topic: nil }])
    expect(result.to_s).not_to include(users(:sunny_bishopric).email)
  end

  it "gives no scheduler for an unassigned meeting" do
    meeting.scheduler = nil
    expect(described_class.call(meeting)[:scheduler]).to be_nil
  end

  it "gives the songs in program order, prelude first" do
    meeting.songs.build(song_type: :closing_hymn, title: "Abide with Me #166")
    meeting.songs.build(song_type: :prelude, title: "Air on the G String")

    expect(described_class.call(meeting)[:songs].pluck(:song_type)).to eq(%w[prelude opening_hymn closing_hymn])
  end

  describe ".attributes" do
    it "gives only the meeting's own fields, for a write's changes" do
      expect(described_class.attributes(meeting)).to eq(date: Date.new(2026, 11, 8), meeting_type: "sacrament_meeting",
                                                        scheduler: "Sunny Bishopric User")
    end
  end
end
