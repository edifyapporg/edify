require "rails_helper"

# The write check every MCP write tool shares (docs/api.md, "Writes"), exercised through a stand-in write tool.
RSpec.describe EdifyMcp::Tool do
  let(:tool) do
    Class.new(described_class) do
      tool_name "stand_in_write"

      def self.call(server_context:)
        return read_only unless write_access?(server_context)

        respond_with({ saved: true })
      end
    end
  end

  def server_context(scopes)
    access_token = ::MCP::Server::OAuth::AccessToken.new(token: "api_token:1", subject: "1", scopes: scopes)
    instance_double(::MCP::ServerContext, auth_info: access_token)
  end

  it "answers a read-only connection with a tool error explaining how to allow changes" do
    response = tool.call(server_context: server_context(%w[read]))

    expect(response.error?).to be(true)
    expect(response.content.first[:text]).to include("read-only", "Settings > Connected Apps", "Settings > API Tokens")
  end

  it "lets a connection with write access through" do
    response = tool.call(server_context: server_context(%w[read write]))

    expect(response.error?).to be(false)
    expect(response.structured_content).to eq(saved: true)
  end
end
