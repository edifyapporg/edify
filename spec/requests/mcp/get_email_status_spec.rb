require "rails_helper"

RSpec.describe "MCP get_email_status" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one.
  let(:user) { users(:pleasant_one).tap { it.update!(admin: true) } }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:email) { users(:sunny_clerk).email }

  before { host! "localhost" }

  def listed_tools
    params = { jsonrpc: "2.0", id: 1, method: "tools/list" }
    post "/mcp", params: params.to_json, headers: McpHelpers::MCP_HEADERS.merge(auth)
    response.parsed_body.dig("result", "tools").pluck("name")
  end

  # Everything Rails writes to the log during the block, at the level production uses.
  def logged
    output = StringIO.new
    logger = ActiveSupport::TaggedLogging.new(Logger.new(output, level: :info))
    Rails.logger.broadcast_to(logger)
    yield
    output.string
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end

  it "reports on the address, with a read-only token, without repeating it" do
    Analytics::MailgunEvent.create!(email: email, event: "failed", status: "550", reason: "bounce", timestamp: 1.hour.ago)
    mcp_call("get_email_status", email: email)

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to include("limit" => 20, "total" => 1)
    expect(mcp_result.dig("structuredContent", "account", "status")).to eq("confirmed")
    expect(mcp_result.dig("structuredContent", "events", 0)).to include("event" => "failed", "reason" => "bounce")
    expect(response.body).not_to include(email)
  end

  it "logs the call without the address, whether or not the arguments are valid" do
    log = logged do
      mcp_call("get_email_status", email: email, limit: 5)
      mcp_call("get_email_status", email: email, limit: 0)
    end

    expect(log).to include("tool=get_email_status", 'arguments={"limit":5}')
    expect(log).not_to include(email)
  end

  it "refuses a missing address, one that isn't an address, and unknown arguments" do
    [{}, { email: "Jane Doe" }, { email: email, unit_id: 2 }].each do |arguments|
      mcp_call("get_email_status", **arguments)
      expect(mcp_result["isError"]).to be(true)
    end
  end

  it "is listed for a site admin" do
    expect(listed_tools).to include("get_email_status")
  end

  context "with a leader who is not an admin" do
    let(:user) { users(:sunny_bishopric) }

    it "is neither listed nor found, and its policy refuses" do
      expect(listed_tools).not_to include("get_email_status")
      mcp_call("get_email_status", email: email)
      expect(response.parsed_body["error"]).to include("data" => "Tool not found: get_email_status")
      expect(Pundit.policy!(user, :email_status)).not_to be_show
    end
  end
end
