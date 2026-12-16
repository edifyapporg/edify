require "rails_helper"

RSpec.describe ::MemberSerializer do
  let(:member) do
    ::Member.new(name: "Doe, Jane", gender: :female, birthdate: 9.years.ago.to_date, email: "jane@example.com",
                 phone_number: "303-555-0100")
  end

  it "gives name, gender, age group, band and no pause, and nothing else" do
    expect(described_class.call(member)).to eq(name: "Doe, Jane", gender: "female", group: "primary", band: "primary",
                                               paused_until: nil, paused_on: nil, paused_by: nil)
  end

  it "gives an adult's decade, never the age or birth year" do
    member.birth_year = 1952

    travel_to(Date.new(2026, 6, 15)) { expect(described_class.call(member)).to include(band: "70s") }
    expect(described_class.call(member).values).not_to include(1952, 74)
  end

  it "gives a pause in effect, with the name of the leader who set it" do
    leader = users(:sunny_bishopric)
    member.assign_attributes(paused_until: Date.current + 30, paused_on: Date.current - 2, paused_by: leader.id)

    expect(described_class.call(member)).to include(paused_until: Date.current + 30, paused_on: Date.current - 2,
                                                    paused_by: leader.name)
  end

  it "gives no pause once it has ended" do
    member.assign_attributes(paused_until: Date.current, paused_on: Date.current - 30,
                             paused_by: users(:sunny_bishopric).id)

    expect(described_class.call(member)).to include(paused_until: nil, paused_on: nil, paused_by: nil)
  end

  it "gives no name when the leader's account is gone" do
    member.assign_attributes(paused_until: Date.current + 30, paused_on: Date.current, paused_by: 0)
    expect(described_class.call(member)).to include(paused_by: nil)
  end
end
