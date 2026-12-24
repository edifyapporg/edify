require "rails_helper"

RSpec.describe Units::Overview do
  subject(:rows) { described_class.new.call }

  let(:sunny_hills) { units(:sunny_hills) }

  def row_for(unit)
    rows.find { it.name == unit.name }
  end

  it "counts each ward's own users, members and future meetings" do
    sunny_hills.meetings.create!(date: 1.week.from_now, meeting_type: :sacrament_meeting)
    sunny_hills.meetings.find_or_create_by!(date: Date.current) { it.meeting_type = :sacrament_meeting }

    expect(row_for(sunny_hills)).to have_attributes(
      users_by_role: { "bishopric" => 1, "clerk" => 1, "music" => 1, "program" => 1, "no_role" => 0 },
      member_count: sunny_hills.members.synced_since(sunny_hills.last_synced_on).count,
      last_imported_on: Date.new(2022, 5, 21),
      future_meeting_count: sunny_hills.meetings.future.count,
      flags: []
    )
    expect(row_for(units(:pleasant_forest))).to have_attributes(
      users_by_role: { "bishopric" => 2, "clerk" => 0, "music" => 0, "program" => 0, "no_role" => 0 },
      future_meeting_count: 0,
      flags: ["nothing_planned"]
    )
  end

  it "leaves out members missing from the last import" do
    attributes = { gender: :male, birth_year: 1970 }
    sunny_hills.members.create!(name: "Zz, Moved", synced_on: sunny_hills.last_synced_on - 1, **attributes)
    expect { sunny_hills.members.create!(name: "Zz, Current", synced_on: sunny_hills.last_synced_on, **attributes) }
      .to change { described_class.new.call.find { it.name == sunny_hills.name }.member_count }.by(1)
    expect(row_for(sunny_hills).member_count).to be < sunny_hills.members.count
  end

  it "raises every flag for an empty ward" do
    unit = Unit.create!(name: "Brand New Ward")
    expect(row_for(unit)).to have_attributes(member_count: 0, last_imported_on: nil,
                                             flags: %w[no_bishopric never_imported nothing_planned])
  end

  it "gives the date the ward was created" do
    unit = Unit.create!(name: "Brand New Ward", created_at: Time.zone.local(2026, 4, 2, 23, 30))
    expect(row_for(unit).created_on).to eq(Date.new(2026, 4, 2))
  end

  it "counts every member of a ward never imported" do
    unit = Unit.create!(name: "Brand New Ward")
    unit.members.create!(name: "Zz, Member", gender: :male, birth_year: 1970)
    expect(row_for(unit).member_count).to eq(1)
  end

  it "counts a ward's users without a role" do
    unit = Unit.create!(name: "Brand New Ward")
    users(:unassigned).update!(unit: unit)
    expect(row_for(unit).users_by_role).to include("bishopric" => 0, "no_role" => 1)
  end

  it "puts wards with a flag first, then sorts by name" do
    sunny_hills.meetings.create!(date: 1.week.from_now, meeting_type: :sacrament_meeting)
    Unit.create!(name: "zion Ward")
    Unit.create!(name: "Aspen Ward")
    expect(rows.map(&:name)).to eq(["Aspen Ward", "Pleasant Forest Ward", "zion Ward", "Sunny Hills 3rd Ward"])
  end
end
