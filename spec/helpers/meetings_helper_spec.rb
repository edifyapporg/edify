require "rails_helper"

describe MeetingsHelper do
  describe "#short_meeting_date" do
    before { travel_to Time.zone.local(2027, 1, 15, 12) }

    {
      "a Sunday this year" => [Date.new(2027, 1, 3), "3 Jan"],
      "a Sunday in an earlier year" => [Date.new(2026, 9, 6), "6 Sep 2026"],
      "a Sunday in a later year" => [Date.new(2028, 1, 2), "2 Jan 2028"],
      "another day this year" => [Date.new(2027, 1, 7), "Thu 7 Jan"],
      "another day in another year" => [Date.new(2026, 12, 25), "Fri 25 Dec 2026"],
    }.each do |description, (date, expected)|
      it "shows #{description} as \"#{expected}\"" do
        expect(helper.short_meeting_date(date)).to eq(expected)
      end
    end
  end

  describe "#short_speaker_name" do
    it "shortens a membership record's name to the first name and the last name's initial" do
      expect(helper.short_speaker_name("Smith, Jane")).to eq("Jane S.")
    end

    it "takes the first name from the end and the initial from the start when the name has more parts" do
      expect(helper.short_speaker_name("Example, Jordan-Whitfield, Alexandra")).to eq("Alexandra E.")
    end

    it "shows a name typed any other way as typed" do
      expect(helper.short_speaker_name("Sister Jones")).to eq("Sister Jones")
      expect(helper.short_speaker_name("Stake high councilor")).to eq("Stake high councilor")
    end
  end
end
