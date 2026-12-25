require "rails_helper"

RSpec.describe "MCP list_import_jobs" do
  include McpHelpers

  # The admin fixture has no unit, and /mcp serves only users assigned to one. This admin is in another ward than the
  # one the import fixture belongs to.
  let(:user) { users(:pleasant_one).tap { it.update!(admin: true) } }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before do
    host! "localhost"
    import_jobs(:import_job_7).update!(created_at: 3.days.ago)
  end

  def listed_tools
    params = { jsonrpc: "2.0", id: 1, method: "tools/list" }
    post "/mcp", params: params.to_json, headers: McpHelpers::MCP_HEADERS.merge(auth)
    response.parsed_body.dig("result", "tools").pluck("name")
  end

  def create_import(status, created_at: Time.current, **attributes)
    ::ImportJob.create!(unit: units(:pleasant_forest), status: status, created_at: created_at, **attributes)
  end

  it "lists every ward's imports, newest first, with a read-only token" do
    create_import(:failed, created_at: 1.day.ago)
    mcp_call("list_import_jobs")

    expect(mcp_result["isError"]).to be(false)
    content = mcp_result["structuredContent"]
    expect(content).to include("outcome" => nil, "limit" => 50, "total" => 2)
    expect(content["import_jobs"].map { it.values_at("unit_name", "status") })
      .to eq([["Pleasant Forest Ward", "failed"], ["Sunny Hills 3rd Ward", "finished"]])
  end

  it "gives none of the member data in the logs and error message" do
    create_import(:failed, logs: "** Failed: Zz, Member **", error_message: '["Member Zz, Member could not be saved"]')
    mcp_call("list_import_jobs")
    expect(mcp_result.dig("structuredContent", "total")).to eq(2)
    expect(response.body).not_to include("Zz, Member")
    expect(response.body).not_to include("Barrows")
  end

  it "returns only failed imports when asked" do
    create_import(:failed)
    create_import(:loading)
    mcp_call("list_import_jobs", outcome: "failed")

    content = mcp_result["structuredContent"]
    expect(content).to include("outcome" => "failed", "total" => 1)
    expect(content["import_jobs"].pluck("status")).to eq(["failed"])
  end

  it "returns only imports that are waiting or running when asked" do
    %i[waiting extracting transforming loading finished failed].each { create_import(it) }
    mcp_call("list_import_jobs", outcome: "unfinished")

    content = mcp_result["structuredContent"]
    expect(content).to include("total" => 4)
    expect(content["import_jobs"].pluck("status")).to match_array(%w[waiting extracting transforming loading])
  end

  it "returns at most limit imports, and still says how many there are" do
    create_import(:finished)
    mcp_call("list_import_jobs", limit: 1)

    content = mcp_result["structuredContent"]
    expect(content).to include("limit" => 1, "total" => 2)
    expect(content["import_jobs"].pluck("unit_name")).to eq(["Pleasant Forest Ward"])
  end

  [{ limit: 0 }, { limit: 201 }, { outcome: "finished" }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_import_jobs", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  it "is listed for a site admin" do
    expect(listed_tools).to include("list_import_jobs")
  end

  context "with a leader who is not an admin" do
    let(:user) { users(:sunny_bishopric) }

    it "is neither listed nor found" do
      expect(listed_tools).not_to include("list_import_jobs")
      mcp_call("list_import_jobs")
      expect(response.parsed_body["error"]).to include("data" => "Tool not found: list_import_jobs")
    end

    it "leaves the leader's own Imports page open, which the tool's policy doesn't govern" do
      policy = Pundit.policy!(user, ::ImportJob)
      expect(policy).to have_attributes(index?: true, index_every_unit?: false)
    end
  end
end
