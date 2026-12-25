require "rails_helper"

RSpec.describe "MCP list_units" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one.
  let(:user) { users(:sunny_bishopric).tap { it.update!(admin: true) } }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before { host! "localhost" }

  def listed_tools
    params = { jsonrpc: "2.0", id: 1, method: "tools/list" }
    post "/mcp", params: params.to_json, headers: McpHelpers::MCP_HEADERS.merge(auth)
    response.parsed_body.dig("result", "tools").pluck("name")
  end

  it "lists every ward, not only the admin's own, with a read-only token" do
    mcp_call("list_units")

    expect(mcp_result["isError"]).to be(false)
    content = mcp_result["structuredContent"]
    expect(content).to include("limit" => 100, "total" => 2)
    expect(content["units"].pluck("name")).to contain_exactly("Sunny Hills 3rd Ward", "Pleasant Forest Ward")
    expect(content["units"].map(&:keys)).to all(
      eq(%w[name created_on flags users_by_role member_count last_imported_on future_meeting_count
            last_active_on])
    )
  end

  it "names no member or user" do
    mcp_call("list_units")
    names = ::Member.pluck(:name) + ::User.pluck(:first_name, :email).flatten
    expect(names.compact.select { response.body.include?(it) }).to be_empty
  end

  it "returns at most limit wards, and still says how many there are" do
    mcp_call("list_units", limit: 1)
    content = mcp_result["structuredContent"]
    expect(content).to include("limit" => 1, "total" => 2)
    # The ward with a flag, since those come first.
    expect(content["units"].pluck("name")).to eq(["Pleasant Forest Ward"])
  end

  [{ limit: 0 }, { limit: 501 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_units", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  it "is listed for a site admin" do
    expect(listed_tools).to include("list_units")
  end

  context "with a leader who is not an admin" do
    let(:user) { users(:sunny_bishopric) }

    it "is neither listed nor found" do
      expect(listed_tools).not_to include("list_units")
      mcp_call("list_units")
      expect(response.parsed_body["error"]).to include("data" => "Tool not found: list_units")
    end
  end

  it "stops working as soon as the user is no longer an admin" do
    auth
    user.update!(admin: false)
    mcp_call("list_units")
    expect(response.parsed_body["error"]).to include("data" => "Tool not found: list_units")
  end
end
