require "rails_helper"

RSpec.describe "MCP list_unmatched_speakers" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before do
    host! "localhost"
    meeting = unit.meetings.create!(date: Date.new(2026, 3, 1), meeting_type: :sacrament_meeting)
    meeting.talks.create!(speaker_name: "Mo Predovic")
    meeting.talks.create!(speaker_name: "Mo Predovic")
    meeting.talks.create!(speaker_name: "Wayland Hill")
  end

  it "lists the ward's speaker names that match no member, with members they may mean" do
    mcp_call("list_unmatched_speakers")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      "limit" => 25, "total_speakers" => 3, "total_talks" => 4,
      "speakers" => [
        { "speaker" => "Mo Predovic", "talks" => 2, "first_date" => "2026-03-01", "last_date" => "2026-03-01",
          "likely_members" => ["Predovic, Mohamed"] },
        { "speaker" => "Wayland Hill", "talks" => 1, "first_date" => "2026-03-01", "last_date" => "2026-03-01",
          "likely_members" => [] },
        { "speaker" => "Ghibli, Gordon", "talks" => 1, "first_date" => "2022-04-10", "last_date" => "2022-04-10",
          "likely_members" => [] },
      ]
    )
  end

  it "suggests no member the leader's settings hide, such as one who has moved out" do
    mcp_call("list_unmatched_speakers")
    expect(response.body).not_to include("Hill, Waylon")
  end

  it "takes a limit" do
    mcp_call("list_unmatched_speakers", limit: 1)
    expect(mcp_result.dig("structuredContent", "speakers").pluck("speaker")).to eq(["Mo Predovic"])
  end

  it "gives nothing about the members besides their names" do
    mcp_call("list_unmatched_speakers")
    expect(response.body).not_to include("gender", "band", members(:predovic_mohamed).phone_number.to_s)
  end

  [{ limit: 0 }, { limit: 101 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_unmatched_speakers", **arguments)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  context "with a program role, which cannot see the talks page" do
    let(:user) { users(:sunny_program) }

    it "answers with a tool error" do
      mcp_call("list_unmatched_speakers")
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end

  it "logs the limit, but not the results" do
    allow(Rails.logger).to receive(:info)

    mcp_call("list_unmatched_speakers")

    expect(Rails.logger).to have_received(:info).with(/tool=list_unmatched_speakers .* arguments=\{"limit":25\}/)
    expect(Rails.logger).not_to have_received(:info).with(/Mo Predovic/)
  end
end
