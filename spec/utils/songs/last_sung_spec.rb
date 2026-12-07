require "rails_helper"

RSpec.describe ::Songs::LastSung do
  let(:unit) { units(:sunny_hills) }

  around { |example| travel_to(Date.new(2026, 12, 7)) { example.run } }

  def sing(title, on:, as: :opening_hymn, in_unit: unit)
    meeting = in_unit.meetings.find_or_create_by!(date: on) { it.meeting_type = :sacrament_meeting }
    meeting.songs.create!(song_type: as, title: title)
  end

  def last_sung(title, titles: [title])
    described_class.new(unit: unit, titles: titles)[title]
  end

  it "gives the latest meeting that sang the title" do
    sing("How Firm a Foundation #85", on: Date.new(2026, 6, 7))
    sing("How Firm a Foundation #85", on: Date.new(2026, 11, 1))

    expect(last_sung("How Firm a Foundation #85")).to eq(Date.new(2026, 11, 1))
  end

  it "matches whatever the capitalization or spacing" do
    sing("  how firm a   FOUNDATION #85 ", on: Date.new(2026, 11, 1))
    expect(last_sung("How Firm a Foundation #85")).to eq(Date.new(2026, 11, 1))
  end

  it "counts today's meeting but not a later one" do
    sing("How Firm a Foundation #85", on: Date.new(2026, 12, 7))
    sing("How Firm a Foundation #85", on: Date.new(2026, 12, 14))

    expect(last_sung("How Firm a Foundation #85")).to eq(Date.new(2026, 12, 7))
  end

  it "leaves out prelude and postlude" do
    sing("How Firm a Foundation #85", on: Date.new(2026, 11, 1), as: :prelude)
    sing("How Firm a Foundation #85", on: Date.new(2026, 11, 8), as: :postlude)

    expect(last_sung("How Firm a Foundation #85")).to be_nil
  end

  it "counts only the unit's own meetings" do
    sing("How Firm a Foundation #85", on: Date.new(2026, 11, 1), in_unit: units(:pleasant_forest))
    expect(last_sung("How Firm a Foundation #85")).to be_nil
  end

  it "answers for several titles at once, nil for those never sung" do
    sing("How Firm a Foundation #85", on: Date.new(2026, 11, 1))
    sing("The Spirit of God #2", on: Date.new(2026, 10, 4))
    titles = ["How Firm a Foundation #85", "The Spirit of God #2", "Abide with Me #166"]

    result = described_class.new(unit: unit, titles: titles)

    expect(titles.map { result[it] }).to eq([Date.new(2026, 11, 1), Date.new(2026, 10, 4), nil])
  end

  it "answers nothing for no titles" do
    expect(described_class.new(unit: unit, titles: [])["anything"]).to be_nil
  end
end
