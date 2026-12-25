require "rails_helper"

RSpec.describe Announcement do
  describe ".current" do
    around { |example| travel_to(Time.zone.local(2026, 12, 24, 12)) { example.run } }

    it "gives the entries of the last six months, newest first" do
      older = described_class.create!(name: "Older", description: "Text.", published_at: Time.zone.local(2026, 6, 24, 12, 1))
      described_class.create!(name: "Too old", description: "Text.", published_at: Time.zone.local(2026, 6, 24, 11, 59))
      newer = described_class.create!(name: "Newer", description: "Text.", published_at: Time.zone.local(2026, 12, 23))

      expect(described_class.current).to eq([newer, older])
    end
  end
end
