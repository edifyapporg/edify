require "rails_helper"

RSpec.describe ::UnitOverviewSerializer do
  let(:row) do
    Units::Overview::Row.new(
      name: "Sunny Hills 3rd Ward",
      users_by_role: { "bishopric" => 0, "clerk" => 1, "music" => 0, "program" => 0, "no_role" => 0 },
      member_count: 12, last_imported_on: Date.new(2026, 5, 21), future_meeting_count: 3
    )
  end

  it "gives the ward's name, flags, counts and last import date" do
    expect(described_class.call(row)).to eq(
      name: "Sunny Hills 3rd Ward",
      flags: ["no_bishopric"],
      users_by_role: { "bishopric" => 0, "clerk" => 1, "music" => 0, "program" => 0, "no_role" => 0 },
      member_count: 12,
      last_imported_on: "2026-05-21",
      future_meeting_count: 3
    )
  end

  it "gives a null date for a ward never imported" do
    expect(described_class.call(row.with(last_imported_on: nil))).to include(last_imported_on: nil)
  end
end
