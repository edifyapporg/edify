require "rails_helper"

RSpec.describe "Talks" do
  before { login_as users(:sunny_bishopric), scope: :user }

  describe "GET /talks with a search" do
    let(:meeting) { units(:sunny_hills).meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }

    it "searches with a predicate that ignores case" do
      get talks_path

      expect(response.body).to include('name="q[speaker_name_or_purpose_or_topic_i_cont]"')
    end

    it "ignores case, in the speaker, purpose and topic" do
      meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude")
      meeting.talks.create!(speaker_name: "Lee, Ann", purpose: "Youth Speaker")
      meeting.talks.create!(speaker_name: "Jones, Sam", topic: "Faith")

      get talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "SMITH" })
      expect(response.body).to include("Smith, Jane")
      expect(response.body).not_to include("Jones, Sam")

      get talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "youth speaker" })
      expect(response.body).to include("Lee, Ann")

      get talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "gRATITUDE" })
      expect(response.body).to include("Smith, Jane")
      expect(response.body).not_to include("Lee, Ann")
    end
  end
end
