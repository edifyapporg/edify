require "rails_helper"

RSpec.describe "MCP request logging" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before { host! "localhost" }

  # The parameters Rails writes on its "Parameters:" log line, already filtered.
  def logged_parameters(&)
    logged = nil
    callback = ->(event) { logged = event.payload[:params] }
    ::ActiveSupport::Notifications.subscribed(callback, "start_processing.action_controller", &)
    logged
  end

  it "logs the JSON-RPC method and tool name, but not the tool's arguments, and only once" do
    logged = logged_parameters { mcp_call("add_talk", date: "2026-12-06", speaker: "Doe, Jane", topic: "Faith") }

    expect(logged).to eq("jsonrpc" => "2.0", "id" => 1, "method" => "tools/call",
                         "params" => { "name" => "add_talk", "arguments" => "[FILTERED]" },
                         "controller" => "mcp", "action" => "handle")
    # The tool still gets its arguments, which the transport reads from the raw body.
    expect(mcp_error_text).to eq("The ward has no meeting on 2026-12-06. Create the meeting first, with its meeting type.")
  end

  it "leaves other parameters named arguments alone" do
    log_filter = ::ActiveSupport::ParameterFilter.new(::Rails.application.config.filter_parameters)

    expect(log_filter.filter("arguments" => [1], "params" => { "arguments" => { "speaker" => "Doe, Jane" } }))
      .to eq("arguments" => [1], "params" => { "arguments" => "[FILTERED]" })
  end
end
