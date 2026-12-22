require "rails_helper"

RSpec.describe Talks::UnmatchedSpeakers do
  subject(:query) { described_class.new(unit: unit, members: unit.members, limit: limit) }

  let(:unit) { units(:sunny_hills) }
  let(:limit) { 25 }

  def talk(on:, speaker:, in_unit: unit)
    meeting = in_unit.meetings.find_or_create_by!(date: on) { |m| m.meeting_type = :sacrament_meeting }
    meeting.talks.create!(speaker_name: speaker)
  end

  before do
    unit.members.create!(name: "Chill, Ada", gender: :female, birthdate: 40.years.ago.to_date)
    talk(on: Date.new(2026, 1, 4), speaker: "Bro. Hill")
    talk(on: Date.new(2026, 3, 1), speaker: "Bro. Hill")
    talk(on: Date.new(2026, 2, 1), speaker: "Wayland Hill")
    talk(on: Date.new(2026, 2, 8), speaker: "Zz, Visitor")
    talk(on: Date.new(2026, 2, 8), speaker: "Hill, Waylon")
    talk(on: Date.new(2026, 2, 8), speaker: "Zz, Other Ward", in_unit: units(:pleasant_forest))
  end

  it "groups the unit's unlinked talks by speaker name, most talks first, then the most recent" do
    expect(query.call.map(&:to_h)).to eq(
      [
        { speaker: "Bro. Hill", talks: 2, first_date: Date.new(2026, 1, 4), last_date: Date.new(2026, 3, 1),
          likely_members: ["Chill, Ada", "Hill, Waylon"] },
        { speaker: "Zz, Visitor", talks: 1, first_date: Date.new(2026, 2, 8), last_date: Date.new(2026, 2, 8),
          likely_members: [] },
        { speaker: "Wayland Hill", talks: 1, first_date: Date.new(2026, 2, 1), last_date: Date.new(2026, 2, 1),
          likely_members: ["Hill, Waylon"] },
        { speaker: "Ghibli, Gordon", talks: 1, first_date: Date.new(2022, 4, 10), last_date: Date.new(2022, 4, 10),
          likely_members: [] },
      ]
    )
  end

  it "counts every unmatched name and talk, beyond the limit" do
    query = described_class.new(unit: unit, members: unit.members, limit: 1)

    expect(query.call.map(&:speaker)).to eq(["Bro. Hill"])
    expect(query.total_speakers).to eq(4)
    expect(query.total_talks).to eq(5)
  end

  it "suggests only the members it is given" do
    query = described_class.new(unit: unit, members: unit.members.where.not(name: "Hill, Waylon"), limit: limit)

    expect(query.call.to_h { [it.speaker, it.likely_members] })
      .to include("Bro. Hill" => ["Chill, Ada"], "Wayland Hill" => [])
  end

  it "suggests no one for a name made only of titles and initials" do
    talk(on: Date.new(2026, 4, 5), speaker: "Sister J.")

    expect(query.call.find { it.speaker == "Sister J." }.likely_members).to eq([])
  end
end
