require "rails_helper"

RSpec.describe "MCP list_access_requests" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one. This admin is in another ward than the
  # one the pending request is to.
  let(:user) { users(:pleasant_one).tap { it.update!(admin: true) } }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before { host! "localhost" }

  def listed_tools
    params = { jsonrpc: "2.0", id: 1, method: "tools/list" }
    post "/mcp", params: params.to_json, headers: McpHelpers::MCP_HEADERS.merge(auth)
    response.parsed_body.dig("result", "tools").pluck("name")
  end

  it "lists requests to other wards, with a read-only token" do
    mcp_call("list_access_requests")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      "limit" => 100, "total" => 1,
      "access_requests" => [
        { "unit_name" => "Sunny Hills 3rd Ward", "requester_name" => "Unassigned User",
          "requested_on" => access_requests(:access_request_1).created_at.to_date.iso8601, "days_waiting" => 0,
          "has_approver" => true },
      ]
    )
  end

  it "gives no email address" do
    mcp_call("list_access_requests")
    expect(response.body).not_to include("@")
  end

  it "returns at most limit requests, and still says how many there are" do
    ::AccessRequest.create!(unit: units(:pleasant_forest), user: users(:new_unit), created_at: 5.days.ago)
    mcp_call("list_access_requests", limit: 1)

    content = mcp_result["structuredContent"]
    expect(content).to include("limit" => 1, "total" => 2)
    expect(content["access_requests"].pluck("requester_name")).to eq(["New Unit User"])
  end

  [{ limit: 0 }, { limit: 501 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_access_requests", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  it "is listed for a site admin" do
    expect(listed_tools).to include("list_access_requests")
  end

  context "with a leader who is not an admin" do
    let(:user) { users(:sunny_bishopric) }

    it "is neither listed nor found" do
      expect(listed_tools).not_to include("list_access_requests")
      mcp_call("list_access_requests")
      expect(response.parsed_body["error"]).to include("data" => "Tool not found: list_access_requests")
    end
  end
end
