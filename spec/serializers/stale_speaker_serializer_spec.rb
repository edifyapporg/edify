require "rails_helper"

RSpec.describe ::StaleSpeakerSerializer do
  it "gives name, gender, age group, band and last talk date only" do
    member = ::Member.new(name: "Doe, Jane", gender: :female, birthdate: 15.years.ago.to_date,
                          email: "jane@example.com", phone_number: "303-555-0100")
    allow(member).to receive(:last_talk_date).and_return(Date.new(2025, 3, 2))

    expect(described_class.call(member)).to eq(name: "Doe, Jane", gender: "female", group: "youth",
                                               band: "messengers_of_hope", last_talk_date: Date.new(2025, 3, 2))
  end

  it "gives an adult's decade, never the age or birth year" do
    member = ::Member.new(name: "Doe, Ruth", gender: :female, birth_year: 1952)
    allow(member).to receive(:last_talk_date).and_return(nil)

    travel_to(Date.new(2026, 6, 15)) { expect(described_class.call(member)).to include(band: "70s") }
    expect(described_class.call(member).values).not_to include(1952, 74)
  end
end
