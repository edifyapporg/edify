require "rails_helper"

RSpec.describe "MCP rename_speaker" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:access) { "read_write" }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: access) }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let!(:talk) do
    unit.meetings.create!(date: Date.new(2026, 3, 1), meeting_type: :sacrament_meeting)
        .talks.create!(speaker_name: "Mo Predovic")
  end

  before { host! "localhost" }

  it "previews by default" do
    mcp_call("rename_speaker", speaker: "Mo Predovic", new_speaker: "Predovic, Mohamed")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to include("dry_run" => true, "member_match" => "one")
    expect(mcp_result.dig("structuredContent", "changes").pluck("date")).to eq(["2026-03-01"])
    expect(talk.reload.speaker_name).to eq("Mo Predovic")
  end

  it "renames and links the talks with dry_run false" do
    mcp_call("rename_speaker", speaker: "Mo Predovic", new_speaker: "Predovic, Mohamed", dry_run: false)

    expect(talk.reload).to have_attributes(speaker_name: "Predovic, Mohamed", member: members(:predovic_mohamed))
  end

  it "explains a name no unlinked talk gives" do
    mcp_call("rename_speaker", speaker: "Bro. Nobody", new_speaker: "Predovic, Mohamed")

    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to start_with("No talk in the ward that matches no member gives the speaker name")
  end

  it "refuses a call without new_speaker" do
    mcp_call("rename_speaker", speaker: "Mo Predovic")
    expect(mcp_error_text).to eq("Missing required arguments: new_speaker")
  end

  [{ speaker: "", new_speaker: "X" }, { speaker: "A", new_speaker: "B", unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("rename_speaker", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  context "with a read-only token" do
    let(:access) { "read" }

    it "explains that it can't make changes" do
      mcp_call("rename_speaker", speaker: "Mo Predovic", new_speaker: "Predovic, Mohamed", dry_run: false)

      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
      expect(talk.reload.speaker_name).to eq("Mo Predovic")
    end
  end

  context "with a music role, which cannot change talks" do
    let(:user) { users(:sunny_music) }

    it "answers with a tool error" do
      mcp_call("rename_speaker", speaker: "Mo Predovic", new_speaker: "Predovic, Mohamed")
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end
end
