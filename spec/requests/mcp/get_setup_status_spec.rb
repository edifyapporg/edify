require "rails_helper"

RSpec.describe "MCP get_setup_status" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before { host! "localhost" }

  it "answers with the ward's counts and dates" do
    mcp_call("get_setup_status")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      Units::SetupStatus.new(user: user).call.deep_stringify_keys
    )
    expect(mcp_result["structuredContent"].keys).to eq(%w[members meetings unmatched_speakers])
  end

  it "names no member" do
    mcp_call("get_setup_status")
    expect(response.body).not_to include(members(:hill_waylon).name, "Ghibli")
  end

  it "refuses an argument by its schema" do
    mcp_call("get_setup_status", unit_id: 2)
    expect(mcp_error_text).to start_with("Invalid arguments")
  end

  context "with a music role" do
    let(:user) { users(:sunny_music) }

    it "answers with a tool error" do
      mcp_call("get_setup_status")
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end
end
