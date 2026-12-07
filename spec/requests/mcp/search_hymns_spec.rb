require "rails_helper"

RSpec.describe "MCP search_hymns" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  before { host! "localhost" }

  it "answers what GET /api/v1/hymns answers, with when the ward last sang each hymn" do
    meeting = user.unit.meetings.create!(date: Date.new(2026, 11, 29), meeting_type: :sacrament_meeting)
    meeting.songs.create!(song_type: :sacrament_hymn, title: "An Angel from on High #328")

    mcp_call("search_hymns", query: "an angel from on high")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      "query" => "an angel from on high",
      "limit" => 50,
      "hymns" => [
        { "number" => 13, "title" => "An Angel from on High", "song_title" => "An Angel from on High #13",
          "last_sung" => nil },
        { "number" => 328, "title" => "An Angel from on High", "song_title" => "An Angel from on High #328",
          "last_sung" => "2026-11-29" },
      ]
    )
  end

  it "lists hymns in number order up to the limit without a query" do
    mcp_call("search_hymns", limit: 2)

    content = mcp_result["structuredContent"]
    expect(content).to include("query" => nil, "limit" => 2)
    expect(content["hymns"].pluck("number")).to eq(::Edify::Hymns.database.first(2).map(&:first))
  end

  it "lists the whole hymnbook for a large limit, since it has no maximum" do
    mcp_call("search_hymns", limit: 100_000)
    expect(mcp_result.dig("structuredContent", "hymns").size).to eq(::Edify::Hymns.database.size)
  end

  it "finds a hymn by its title as Edify stores it" do
    mcp_call("search_hymns", query: "Come, Follow Me #116")
    expect(mcp_result.dig("structuredContent", "hymns").pluck("number")).to eq([116])
  end

  it "finds a hymn by number" do
    mcp_call("search_hymns", query: "#85")
    expect(mcp_result.dig("structuredContent", "hymns").pluck("song_title")).to eq(["How Firm a Foundation #85"])
  end

  [{ query: "   " }, { query: "" }, { limit: 0 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments}" do
      expect(::Edify::Hymns).not_to receive(:search)
      mcp_call("search_hymns", **arguments)
      expect(mcp_result["isError"]).to be(true)
    end
  end

  context "with a program role, which sees songs on the meetings page" do
    let(:user) { users(:sunny_program) }

    it "is allowed" do
      mcp_call("search_hymns", query: "85")
      expect(mcp_result["isError"]).to be(false)
    end
  end

  it "logs the call's arguments" do
    allow(Rails.logger).to receive(:info)
    mcp_call("search_hymns", query: "firm")
    expect(Rails.logger).to have_received(:info).with(/tool=search_hymns .* arguments=\{"query":"firm","limit":50\}/)
  end
end
