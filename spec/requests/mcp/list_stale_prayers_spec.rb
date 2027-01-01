require "rails_helper"

RSpec.describe "MCP list_stale_prayers" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  # Pins the band in the exact response below: on this date, born 1950 is "70s".
  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  before do
    host! "localhost"
    unit.members.update_all(birth_year: 1970)
    unit.meetings.update_all(opening_prayer_name: nil, closing_prayer_name: nil)
    unit.members.create!(name: "Zzlee, Ann", gender: :female, birth_year: 1950, synced_on: unit.last_synced_on,
                         phone_number: "303-555-0100", email: "member@example.com",
                         paused_until: Date.new(2026, 9, 1))
    unit.meetings.create!(date: "2024-03-03", meeting_type: :sacrament_meeting, opening_prayer_name: "Ann Zzlee")
    unit.meetings.create!(date: "2026-03-01", meeting_type: :sacrament_meeting, closing_prayer_name: "Annie Zzlee")
  end

  it "lists who hasn't prayed lately, and recent names it can't place" do
    mcp_call("list_stale_prayers", group: "70s", gender: "female")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      "months" => 12, "group" => "70s", "gender" => "female", "prayed_before" => "2025-06-15",
      "on_record_since" => "2024-03-03",
      "members" => [{ "name" => "Zzlee, Ann", "gender" => "female", "group" => "adult", "band" => "70s",
                      "last_prayer_date" => "2024-03-03", "paused_until" => "2026-09-01" }],
      "unmatched" => [{ "name" => "Annie Zzlee", "last_date" => "2026-03-01" }]
    )
    expect(response.body).not_to include("303-555-0100", "@example.com")
  end

  it "leaves out Primary children unless asked for them" do
    unit.members.create!(name: "Zzchild, Cora", gender: :female, birth_year: 2016, synced_on: unit.last_synced_on)

    mcp_call("list_stale_prayers", limit: 200)
    expect(mcp_result["structuredContent"]["group"]).to eq("youth,adult")
    expect(response.body).to include("Zzlee, Ann")
    expect(response.body).not_to include("Zzchild, Cora")

    mcp_call("list_stale_prayers", group: "primary")
    expect(mcp_result["structuredContent"]["members"].pluck("name")).to eq(["Zzchild, Cora"])
  end

  it "refuses an unknown group" do
    mcp_call("list_stale_prayers", group: "elders")
    expect(mcp_error_text).to start_with("group must be primary, youth or adult")
  end

  [{ months: 0 }, { limit: 201 }, { gender: "f" }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_stale_prayers", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  context "with a music role" do
    let(:user) { users(:sunny_music) }

    it "answers with a tool error" do
      mcp_call("list_stale_prayers")
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end
end
