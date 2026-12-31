require "rails_helper"

RSpec.describe "MCP add_announcement" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one.
  let(:user) { users(:sunny_bishopric).tap { it.update!(admin: true) } }
  let(:access) { "read_write" }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: access) }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:arguments) { { announcement_type: "new", name: "Plan with Claude", description: "Connect Claude to Edify." } }

  before { host! "localhost" }

  def listed_tools
    post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
                 headers: McpHelpers::MCP_HEADERS.merge(auth)
    response.parsed_body.dig("result", "tools")
  end

  def listed_tool_names
    listed_tools.pluck("name")
  end

  def tool_description(name)
    listed_tools.find { it["name"] == name }["description"]
  end

  it "is listed for an admin, with the other admin tools, after the leaders' tools" do
    names = listed_tool_names
    expect(names.last(9)).to eq(%w[list_announcements add_announcement update_announcement delete_announcement
                                   list_units list_access_requests list_import_jobs get_system_status
                                   get_email_status])
    expect(names).to include("list_meetings")
  end

  it "tells the assistant to list the announcements first" do
    description = tool_description("add_announcement")
    expect(description).to include("Call list_announcements first")
  end

  it "previews by default" do
    expect { mcp_call("add_announcement", **arguments) }.not_to change(::Announcement, :count)

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to include("dry_run" => true)
    expect(mcp_result.dig("structuredContent", "announcement"))
      .to include("announcement_type" => "new", "name" => "Plan with Claude")
  end

  it "adds the announcement with dry_run false" do
    expect { mcp_call("add_announcement", **arguments, dry_run: false) }.to change(::Announcement, :count).by(1)
    expect(::Announcement.last).to have_attributes(name: "Plan with Claude", description: "Connect Claude to Edify.")
  end

  it "refuses an unknown type and unknown arguments by its schema" do
    mcp_call("add_announcement", **arguments, announcement_type: "news")
    expect(mcp_error_text).to start_with("Invalid arguments")

    mcp_call("add_announcement", **arguments, unit_id: 2)
    expect(mcp_error_text).to start_with("Invalid arguments")
  end

  context "with a read-only token" do
    let(:access) { "read" }

    it "explains that it can't make changes" do
      expect { mcp_call("add_announcement", **arguments, dry_run: false) }.not_to change(::Announcement, :count)
      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
    end
  end

  context "with a leader who is not an admin" do
    let(:user) { users(:sunny_bishopric) }

    it "is not listed" do
      expect(listed_tool_names).not_to include("add_announcement")
    end

    it "is not found" do
      expect { mcp_call("add_announcement", **arguments, dry_run: false) }.not_to change(::Announcement, :count)
      expect(response.parsed_body["error"]).to include("message" => "Invalid params", "data" => "Tool not found: add_announcement")
    end
  end
end
