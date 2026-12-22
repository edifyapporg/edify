require "rails_helper"

RSpec.describe "MCP plan_meetings" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:access) { "read_write" }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: access) }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:arguments) do
    { from: "2026-06-03", to: "2026-06-14", meeting_type: "sacrament_meeting",
      exceptions: [{ date: "2026-06-07", meeting_type: "testimony_meeting" }] }
  end

  around { |example| travel_to(Date.new(2026, 6, 3)) { example.run } }

  before { host! "localhost" }

  it "previews by default, listing every date with its type" do
    expect { mcp_call("plan_meetings", **arguments) }.not_to change(Meeting, :count)

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]).to eq(
      "dry_run" => true,
      "meetings" => [{ "date" => "2026-06-07", "meeting_type" => "testimony_meeting" },
                     { "date" => "2026-06-14", "meeting_type" => "sacrament_meeting" }],
      "skipped" => []
    )
  end

  it "creates the meetings with dry_run false" do
    expect { mcp_call("plan_meetings", **arguments, dry_run: false) }.to change(unit.meetings, :count).by(2)
  end

  it "explains a date that isn't real" do
    mcp_call("plan_meetings", **arguments, to: "2026-06-31")
    expect(mcp_error_text).to eq("2026-06-31 is not a real date. Use YYYY-MM-DD.")
  end

  it "explains a refusal" do
    mcp_call("plan_meetings", **arguments, from: "2026-06-01")
    expect(mcp_error_text).to eq("from must be today or later. Enter past meetings with import_meetings.")
  end

  [
    { meeting_type: "fireside" },
    { exceptions: [{ date: "2026-06-07" }] },
    { exceptions: [{ date: "2026-06-07", meeting_type: "testimony_meeting", scheduler: "me" }] },
    { unit_id: 2 },
  ].each do |extra|
    it "refuses #{extra} by its schema" do
      mcp_call("plan_meetings", **arguments, **extra)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  it "logs the range and types" do
    allow(Rails.logger).to receive(:info)

    mcp_call("plan_meetings", **arguments)

    expect(Rails.logger).to have_received(:info).with(
      /tool=plan_meetings .* arguments=\{"from":"2026-06-03","to":"2026-06-14","meeting_type":"sacrament_meeting","exceptions":\[\{"date":"2026-06-07","meeting_type":"testimony_meeting"\}\],"dry_run":true\}/
    )
  end

  context "with a music role" do
    let(:user) { users(:sunny_music) }

    it "plans meetings, as a music leader may create them" do
      expect { mcp_call("plan_meetings", **arguments, dry_run: false) }.to change(unit.meetings, :count).by(2)
    end
  end

  context "with a read-only token" do
    let(:access) { "read" }

    it "explains that it can't make changes" do
      mcp_call("plan_meetings", **arguments, dry_run: false)
      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
    end
  end
end
