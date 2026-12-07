require "rails_helper"

RSpec.describe ::HymnSerializer do
  let(:hymn) { ::Edify::Hymns::Hymn.new(number: 85, title: "How Firm a Foundation") }

  it "gives number, title, song title and when it was last sung" do
    expect(described_class.call(hymn, last_sung: Date.new(2026, 11, 1)))
      .to eq(number: 85, title: "How Firm a Foundation", song_title: "How Firm a Foundation #85",
             last_sung: Date.new(2026, 11, 1))
  end

  it "lists hymns with the unit's last-sung dates" do
    meeting = units(:sunny_hills).meetings.create!(date: Date.current - 7, meeting_type: :sacrament_meeting)
    meeting.songs.create!(song_type: :opening_hymn, title: "How Firm a Foundation #85")
    other = ::Edify::Hymns::Hymn.new(number: 166, title: "Abide with Me")

    expect(described_class.list([hymn, other], unit: units(:sunny_hills)).pluck(:last_sung))
      .to eq([Date.current - 7, nil])
  end
end
