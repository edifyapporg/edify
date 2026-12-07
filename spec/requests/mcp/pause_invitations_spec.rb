require "rails_helper"

RSpec.describe "MCP pause_invitations" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:content) { mcp_result["structuredContent"] }
  let(:member) { members(:bartell_randal) }

  around { |example| travel_to(Date.new(2026, 12, 7)) { example.run } }

  before { host! "localhost" }

  def pause(**arguments)
    mcp_call("pause_invitations", member: "Bartell, Randal", paused_until: "2027-03-01", **arguments)
  end

  it "previews by default, answering as POST /api/v1/members/pause does and saving nothing" do
    pause

    expect(mcp_result["isError"]).to be(false)
    expect(content.keys).to eq(%w[dry_run changes pause])
    expect(content["pause"]).to eq("member" => "Bartell, Randal", "paused_until" => "2027-03-01")
    expect(member.reload.paused_until).to be_nil
  end

  it "pauses when dry_run is false, and logs it" do
    allow(::Rails.logger).to receive(:info).and_call_original

    pause(dry_run: false)

    expect(member.reload).to have_attributes(paused_until: Date.new(2027, 3, 1), paused_by: user.id)
    expect(::Rails.logger).to have_received(:info).with(a_string_starting_with("[write] via=mcp"))
  end

  it "leaves a paused member out of list_stale_speakers" do
    pause(dry_run: false)
    mcp_call("list_stale_speakers", limit: 100)
    expect(response.body).not_to include("Bartell, Randal")
  end

  it "ends a pause given null" do
    member.update!(paused_until: Date.new(2027, 1, 1), paused_on: Date.current, paused_by: user.id)

    pause(paused_until: nil, dry_run: false)

    expect(member.reload.paused_until).to be_nil
  end

  [
    [{ paused_until: "2027-02-30" }, "2027-02-30 is not a real date. Use YYYY-MM-DD."],
    [{ paused_until: "2026-12-01" }, "paused_until must be after today."],
    [{ member: "Nobody, Here" }, "No member of the ward is named Nobody, Here. Use search_members to see how the " \
                                 "name is recorded."],
  ].each do |arguments, message|
    it "refuses #{arguments}" do
      pause(**arguments)

      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to eq(message)
    end
  end

  [{ paused_until: "March 1" }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      pause(**arguments)

      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to match(/\AInvalid arguments/)
    end
  end

  it "requires paused_until" do
    mcp_call("pause_invitations", member: "Bartell, Randal")
    expect(mcp_error_text).to eq("Missing required arguments: paused_until")
  end

  context "with a read-only connection" do
    let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read") }

    it "explains that it can't make changes" do
      pause(dry_run: false)

      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
      expect(member.reload.paused_until).to be_nil
    end
  end

  context "with a clerk" do
    let(:user) { users(:sunny_clerk) }

    it "is not allowed, as in the web app" do
      pause(dry_run: false)

      expect(mcp_result["isError"]).to be(true)
      expect(member.reload.paused_until).to be_nil
    end
  end
end
