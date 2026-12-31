require "rails_helper"

RSpec.describe "MCP list_paused_members" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  def create_member(name, paused_until, in_unit: unit, **attributes)
    in_unit.members.create!(name: name, gender: :female, birth_year: 1980, synced_on: in_unit.last_synced_on,
                            phone_number: "303-555-0100", email: "member@example.com", paused_until: paused_until,
                            **attributes)
  end

  # Pins the band in the exact response below: on this date, born 1980 is "40s".
  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  before do
    host! "localhost"
    unit.members.update_all(paused_until: nil)
    create_member("Zz, Later", Date.new(2026, 9, 1))
    create_member("Zz, Sooner", Date.new(2026, 6, 16), paused_on: Date.new(2026, 6, 1), paused_by: user.id)
    create_member("Zz, Ends Today", Date.new(2026, 6, 15))
    create_member("Zz, Never", nil)
    create_member("Zz, Moved", Date.new(2026, 9, 1), synced_on: unit.last_synced_on - 1)
    create_member("Zz, Other Ward", Date.new(2026, 9, 1), in_unit: units(:pleasant_forest))
  end

  it "lists the ward's paused members, those whose pause ends soonest first" do
    mcp_call("list_paused_members")

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      "limit" => 50,
      "total" => 2,
      "members" => [
        { "name" => "Zz, Sooner", "gender" => "female", "group" => "adult", "band" => "40s",
          "paused_until" => "2026-06-16", "paused_on" => "2026-06-01", "paused_by" => user.name },
        { "name" => "Zz, Later", "gender" => "female", "group" => "adult", "band" => "40s",
          "paused_until" => "2026-09-01", "paused_on" => nil, "paused_by" => nil },
      ]
    )
  end

  it "counts them all beyond the limit" do
    mcp_call("list_paused_members", limit: 1)

    expect(mcp_result["structuredContent"]).to include("limit" => 1, "total" => 2)
    expect(mcp_result["structuredContent"]["members"].pluck("name")).to eq(["Zz, Sooner"])
  end

  it "never includes contact details" do
    mcp_call("list_paused_members")
    expect(response.body).not_to include("303-555-0100", "@example.com")
  end

  [{ limit: 0 }, { limit: 201 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_paused_members", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  context "with a music role, which cannot see the members page" do
    let(:user) { users(:sunny_music) }

    it "answers with a tool error" do
      mcp_call("list_paused_members")
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end
end
