require "rails_helper"

RSpec.describe ::UnitOverviewSerializer do
  let(:row) do
    Units::Overview::Row.new(
      name: "Sunny Hills 3rd Ward", created_on: Date.new(2026, 4, 2),
      users_by_role: { "bishopric" => 0, "clerk" => 1, "music" => 0, "program" => 0, "no_role" => 0 },
      member_count: 12, last_imported_on: Date.new(2026, 5, 21), future_meeting_count: 3,
      last_active_on: Date.new(2026, 12, 24)
    )
  end

  it "gives the ward's name, creation date, flags, counts, last import date and last activity" do
    expect(described_class.call(row)).to eq(
      name: "Sunny Hills 3rd Ward",
      created_on: "2026-04-02",
      flags: ["no_bishopric"],
      users_by_role: { "bishopric" => 0, "clerk" => 1, "music" => 0, "program" => 0, "no_role" => 0 },
      member_count: 12,
      last_imported_on: "2026-05-21",
      future_meeting_count: 3,
      last_active_on: "2026-12-24"
    )
  end

  it "gives null dates for a ward never imported or used" do
    expect(described_class.call(row.with(last_imported_on: nil, last_active_on: nil)))
      .to include(last_imported_on: nil, last_active_on: nil)
  end
end
