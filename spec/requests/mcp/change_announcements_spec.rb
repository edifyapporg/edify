require "rails_helper"

RSpec.describe "MCP update_announcement and delete_announcement" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one.
  let(:user) { users(:sunny_bishopric).tap { it.update!(admin: true) } }
  let(:access) { "read_write" }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: access) }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let!(:announcement) { ::Announcement.create!(announcement_type: "fix", name: "Faster serch", description: "Quick.") }

  before { host! "localhost" }

  def listed_tools
    post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
                 headers: McpHelpers::MCP_HEADERS.merge(auth)
    response.parsed_body.dig("result", "tools").index_by { it["name"] }
  end

  it "previews an update by default, and saves it with dry_run false" do
    arguments = { name: "Faster serch", new_name: "Faster search" }
    expect { mcp_call("update_announcement", **arguments) }.not_to(change { announcement.reload.name })
    expect(mcp_result.dig("structuredContent", "announcement")).to include("name" => "Faster search", "description" => "Quick.")

    mcp_call("update_announcement", **arguments, dry_run: false)
    expect(mcp_result["structuredContent"]).to include("dry_run" => false)
    expect(announcement.reload.name).to eq("Faster search")
  end

  it "previews a deletion by default, and deletes with dry_run false" do
    expect { mcp_call("delete_announcement", name: "Faster serch") }.not_to change(::Announcement, :count)
    expect(mcp_result.dig("structuredContent", "changes", 0, "before")).to include("description" => "Quick.")

    expect { mcp_call("delete_announcement", name: "Faster serch", dry_run: false) }.to change(::Announcement, :count).by(-1)
  end

  it "marks only the deletion as destructive" do
    hints = listed_tools.values_at("update_announcement", "delete_announcement").map { it.dig("annotations", "destructiveHint") }
    expect(hints).to eq([false, true])
  end

  {
    "update_announcement" => { new_name: "Changed" },
    "delete_announcement" => {},
  }.each do |tool, arguments|
    describe tool do
      it "explains a name no entry has" do
        mcp_call(tool, name: "Nothing", **arguments, dry_run: false)
        expect(mcp_result["isError"]).to be(true)
        expect(mcp_error_text).to start_with("What's New has no announcement named Nothing")
      end

      it "refuses unknown arguments by its schema" do
        mcp_call(tool, name: "Faster serch", **arguments, unit_id: 2)
        expect(mcp_error_text).to start_with("Invalid arguments")
      end

      context "with a read-only token" do
        let(:access) { "read" }

        it "explains that it can't make changes" do
          mcp_call(tool, name: "Faster serch", **arguments, dry_run: false)
          expect(mcp_error_text).to start_with("This connection to Edify is read-only")
          expect(announcement.reload.name).to eq("Faster serch")
        end
      end

      context "with a leader who is not an admin" do
        let(:user) { users(:sunny_bishopric) }

        it "is neither listed nor found" do
          expect(listed_tools).not_to have_key(tool)
          mcp_call(tool, name: "Faster serch", **arguments, dry_run: false)
          expect(response.parsed_body["error"]).to include("data" => "Tool not found: #{tool}")
          expect(announcement.reload.name).to eq("Faster serch")
        end
      end
    end
  end
end
