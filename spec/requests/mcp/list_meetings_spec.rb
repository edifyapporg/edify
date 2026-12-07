require "rails_helper"

RSpec.describe "MCP list_meetings" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:content) { mcp_result["structuredContent"] }

  around { |example| travel_to(Date.new(2026, 11, 1)) { example.run } }

  before do
    host! "localhost"
    unit.meetings.create!(date: Date.new(2026, 11, 8), meeting_type: :sacrament_meeting,
                          scheduler: users(:sunny_bishopric)).tap do |m|
      m.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude", member: members(:bartell_randal))
      m.songs.create!(song_type: :closing_hymn, title: "Abide with Me #166")
      m.songs.create!(song_type: :opening_hymn, title: "Come, Follow Me #116")
    end
    unit.meetings.create!(date: Date.new(2026, 10, 25), meeting_type: :sacrament_meeting)
    unit.meetings.create!(date: Date.new(2027, 3, 7), meeting_type: :stake_conference)
    units(:pleasant_forest).meetings.create!(date: Date.new(2026, 11, 15), meeting_type: :sacrament_meeting)
  end

  it "answers as GET /api/v1/meetings does: today through 84 days, with schedulers, speakers and songs" do
    mcp_call("list_meetings")

    expect(mcp_result["isError"]).to be(false)
    expect(content).to eq(
      "from" => "2026-11-01",
      "to" => "2027-01-24",
      "meetings" => [
        { "date" => "2026-11-08", "meeting_type" => "sacrament_meeting", "scheduler" => "Sunny Bishopric User",
          "speakers" => ["Smith, Jane"],
          "songs" => [{ "song_type" => "opening_hymn", "title" => "Come, Follow Me #116" },
                      { "song_type" => "closing_hymn", "title" => "Abide with Me #166" }] },
      ]
    )
  end

  it "uses the range asked for, earliest first" do
    mcp_call("list_meetings", from: "2026-10-01", to: "2027-03-31")
    expect(content["meetings"].pluck("date")).to eq(%w[2026-10-25 2026-11-08 2027-03-07])
  end

  it "defaults the end to 84 days after a given start" do
    mcp_call("list_meetings", from: "2027-01-01")
    expect(content).to include("from" => "2027-01-01", "to" => "2027-03-26")
    expect(content["meetings"].pluck("date")).to eq(["2027-03-07"])
  end

  it "never includes a linked member's details" do
    mcp_call("list_meetings")
    expect(response.body).not_to include("member", members(:bartell_randal).phone_number)
  end

  [
    [{ from: "2026-02-30" }, "2026-02-30 is not a real date. Use YYYY-MM-DD."],
    [{ from: "2026-11-01", to: "2026-10-01" }, "to must not be before from."],
    [{ from: "2026-01-01", to: "2027-01-03" }, "The range may span at most 366 days."],
  ].each do |arguments, message|
    it "refuses #{arguments}" do
      mcp_call("list_meetings", **arguments)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to eq(message)
    end
  end

  [{ from: "11/1/2026" }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_meetings", **arguments)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to match(/\AInvalid arguments/)
    end
  end

  context "with a leader from another unit" do
    let(:user) { users(:pleasant_one) }

    it "lists only that unit's meetings" do
      mcp_call("list_meetings")
      expect(content["meetings"].pluck("date")).to eq(["2026-11-15"])
    end
  end

  context "with a music leader" do
    let(:user) { users(:sunny_music) }

    it "may list meetings, as on the meetings page" do
      mcp_call("list_meetings")
      expect(mcp_result["isError"]).to be(false)
    end
  end
end
