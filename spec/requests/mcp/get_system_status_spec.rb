require "rails_helper"

RSpec.describe "MCP get_system_status" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one.
  let(:user) { users(:pleasant_one).tap { it.update!(admin: true) } }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before { host! "localhost" }

  def listed_tools
    params = { jsonrpc: "2.0", id: 1, method: "tools/list" }
    post "/mcp", params: params.to_json, headers: McpHelpers::MCP_HEADERS.merge(auth)
    response.parsed_body.dig("result", "tools").pluck("name")
  end

  it "reports the status, with a read-only token" do
    mcp_call("get_system_status")

    expect(mcp_result["isError"]).to be(false)
    content = mcp_result["structuredContent"]
    expect(content.keys).to eq(%w[recurring_jobs queue notices email sign_ups_without_ward failed_join_requests])
    expect(content["queue"].keys).to eq(%w[failed_jobs overdue_count worker_last_seen_at])
    expect(content["notices"].size).to eq(7)
    expect(content["email"].keys).to eq(%w[last_event_at daily_events failures])
  end

  it "takes no arguments" do
    mcp_call("get_system_status", unit_id: 2)
    expect(mcp_error_text).to start_with("Invalid arguments")
  end

  it "is listed for a site admin" do
    expect(listed_tools).to include("get_system_status")
  end

  context "with a leader who is not an admin" do
    let(:user) { users(:sunny_bishopric) }

    it "is neither listed nor found, and its policy refuses" do
      expect(listed_tools).not_to include("get_system_status")
      mcp_call("get_system_status")
      expect(response.parsed_body["error"]).to include("data" => "Tool not found: get_system_status")
      expect(Pundit.policy!(user, :system_status)).not_to be_show
    end
  end
end
