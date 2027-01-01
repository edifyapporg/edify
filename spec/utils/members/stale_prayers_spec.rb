require "rails_helper"

RSpec.describe Members::StalePrayers do
  let(:unit) { Unit.create!(name: "Prayer Ward", first_synced_on: "2026-01-01", last_synced_on: "2026-06-01") }

  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  def member(name, **attributes)
    unit.members.create!(name: name, gender: :female, birth_year: 1980, synced_on: unit.last_synced_on, **attributes)
  end

  def prayers(date, opening, closing = nil)
    unit.meetings.create!(date: date, meeting_type: :sacrament_meeting, opening_prayer_name: opening,
                          closing_prayer_name: closing)
  end

  def query(**)
    described_class.new(unit: unit, members: unit.members.current_since(unit.last_synced_on), **)
  end

  def listed(**)
    query(**).call.map { [it.member.name, it.last_prayer_date&.iso8601] }
  end

  it "lists those with no prayer on record, then the longest since their last, by either name order" do
    ["Never, Nora", "Long, Ago", "Last, Year", "Recent, Rae"].each { member(it) }
    prayers("2023-05-07", "Ago Long", "Year Last")
    prayers("2025-03-02", "Last, Year")
    prayers("2026-05-03", "Sister Rae Recent")

    expect(listed).to eq([["Never, Nora", nil], ["Long, Ago", "2023-05-07"], ["Last, Year", "2025-03-02"]])
    expect(listed(months: 24)).to eq([["Never, Nora", nil], ["Long, Ago", "2023-05-07"]])
    expect(listed(limit: 1)).to eq([["Never, Nora", nil]])
  end

  it "leaves out someone already down for an upcoming prayer" do
    member("Asked, Already")
    prayers("2023-05-07", "Already Asked")
    prayers("2026-06-28", nil, "Already Asked")

    expect(listed).to be_empty
  end

  it "leaves out Primary children unless asked for them" do
    member("Child, Cora", birth_year: 2016)
    member("Youth, Yara", birth_year: 2012)
    member("Adult, Ada")

    expect(listed.map(&:first)).to eq(["Adult, Ada", "Youth, Yara"])
    expect(listed(group: "primary").map(&:first)).to eq(["Child, Cora"])
    expect(listed(group: "primary,youth,adult").map(&:first)).to eq(["Adult, Ada", "Child, Cora", "Youth, Yara"])
  end

  it "narrows by group and gender, still matching names against everyone" do
    member("Lee, Sam Ann", birth_year: 2010)
    member("Lee, Sam Bob", gender: :male)
    prayers("2026-05-03", "Sam Lee")

    expect(listed(group: "youth")).to eq([["Lee, Sam Ann", nil]])
    expect(listed(gender: "male")).to eq([["Lee, Sam Bob", nil]])
    expect(query(group: "youth").unmatched.map(&:name)).to eq(["Sam Lee"])
  end

  it "gives recent names it can't place, latest first, without members who moved out" do
    member("Smith, Jane")
    member("Gone, Gail", synced_on: unit.last_synced_on - 1)
    prayers("2023-05-07", "Old Visitor")
    prayers("2026-04-05", "Jenny Smith", "Gail Gone")
    prayers("2026-05-03", "Jenny  Smith", "President Stake Visitor")
    prayers("2026-05-10", "Jane Smith")

    expect(query.unmatched.map { [it.name, it.last_date.iso8601] })
      .to eq([["Jenny Smith", "2026-05-03"], ["President Stake Visitor", "2026-05-03"]])
  end

  it "says since when prayers are on record" do
    expect(query.on_record_since).to be_nil
    prayers("2024-01-07", nil)
    prayers("2024-02-04", "Jane Smith")
    expect(query.on_record_since).to eq(Date.new(2024, 2, 4))
  end
end
