require "rails_helper"

RSpec.describe "MCP list_announcements" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one.
  let(:user) { users(:sunny_bishopric).tap { it.update!(admin: true) } }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before do
    host! "localhost"
    ::Announcement.create!(announcement_type: "new", name: "Older", description: "First.",
                           published_at: Time.zone.parse("2026-11-01 09:00"))
    ::Announcement.create!(announcement_type: "fix", name: "Newer", description: "Second.",
                           published_at: Time.zone.parse("2026-12-01 09:00"))
  end

  it "lists the announcements newest first, with a read-only token" do
    mcp_call("list_announcements")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      "limit" => 20,
      "announcements" => [
        { "announcement_type" => "fix", "name" => "Newer", "description" => "Second.",
          "published_at" => Time.zone.parse("2026-12-01 09:00").iso8601 },
        { "announcement_type" => "new", "name" => "Older", "description" => "First.",
          "published_at" => Time.zone.parse("2026-11-01 09:00").iso8601 },
      ]
    )
  end

  it "still lists an entry too old for the page" do
    ::Announcement.create!(name: "Long ago", description: "Third.", published_at: 2.years.ago)
    mcp_call("list_announcements")
    expect(mcp_result.dig("structuredContent", "announcements").pluck("name")).to include("Long ago")
  end

  it "returns at most limit announcements" do
    mcp_call("list_announcements", limit: 1)
    expect(mcp_result.dig("structuredContent", "announcements").pluck("name")).to eq(["Newer"])
  end

  [{ limit: 0 }, { limit: 101 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_announcements", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  context "with a leader who is not an admin" do
    let(:user) { users(:sunny_bishopric) }

    it "is not found" do
      mcp_call("list_announcements")
      expect(response.parsed_body["error"]).to include("data" => "Tool not found: list_announcements")
    end
  end
end
