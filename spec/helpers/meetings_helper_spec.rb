require "rails_helper"

describe MeetingsHelper do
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
