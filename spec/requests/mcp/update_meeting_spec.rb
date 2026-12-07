require "rails_helper"

RSpec.describe "MCP update_meeting" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:content) { mcp_result["structuredContent"] }
  let!(:meeting) do
    unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting, scheduler: user,
                          presider_name: "Bishop Young")
  end

  before { host! "localhost" }

  def update_meeting(**arguments)
    mcp_call("update_meeting", date: "2026-12-06", **arguments)
  end

  it "previews by default, answering as PATCH /api/v1/meetings/:date does and saving nothing" do
    update_meeting(meeting_type: "testimony_meeting", chorister: "Sister Lee")

    expect(mcp_result["isError"]).to be(false)
    expect(content.keys).to eq(%w[dry_run changes meeting])
    expect(content["dry_run"]).to be(true)
    change = content["changes"].sole
    expect(change).to include("action" => "update", "record" => "meeting")
    expect(change["before"]).to include("meeting_type" => "sacrament_meeting")
    expect(change["after"]).to include("meeting_type" => "testimony_meeting")
    expect(change.dig("after", "contributors")).to include("presider" => "Bishop Young", "chorister" => "Sister Lee")
    expect(meeting.reload).to have_attributes(meeting_type: "sacrament_meeting", chorister_name: nil)
  end

  it "saves when dry_run is false, clearing a contributor given an empty string, and logs it" do
    allow(::Rails.logger).to receive(:info).and_call_original

    update_meeting(presider: "", scheduler: "unassigned", dry_run: false)

    expect(mcp_result["isError"]).to be(false)
    expect(meeting.reload).to have_attributes(presider_name: nil, scheduler: nil)
    expect(::Rails.logger).to have_received(:info).with(a_string_starting_with("[write] via=mcp"))
  end

  it "says when the ward has no meeting that day" do
    mcp_call("update_meeting", date: "2026-12-13", organist: "Sister Park")

    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to start_with("The ward has no meeting on 2026-12-13.")
  end

  it "refuses a scheduler outside the bishopric" do
    update_meeting(scheduler: "Nobody Here")

    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to start_with("No bishopric member is named Nobody Here.")
  end

  [{ meeting_type: "picnic" }, { date: "2026-12-06", unit_id: 2 }, { organist: nil }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      update_meeting(**arguments)

      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to match(/\AInvalid arguments/)
    end
  end

  context "with a read-only connection" do
    let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read") }

    it "explains that it can't make changes" do
      update_meeting(organist: "Sister Park", dry_run: false)

      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
      expect(meeting.reload.organist_name).to be_nil
    end
  end

  context "with a music leader" do
    let(:user) { users(:sunny_music) }

    it "may change the contributors" do
      update_meeting(organist: "Sister Park", dry_run: false)
      expect(meeting.reload.organist_name).to eq("Sister Park")
    end

    it "can't change the scheduler" do
      update_meeting(scheduler: "unassigned", dry_run: false)

      expect(mcp_result["isError"]).to be(true)
      expect(meeting.reload.scheduler).to eq(user)
    end
  end

  context "with a leader from another unit" do
    let(:user) { users(:pleasant_one) }

    it "finds no meeting where only the first unit has one" do
      update_meeting(organist: "Sister Park", dry_run: false)

      expect(mcp_error_text).to start_with("The ward has no meeting on 2026-12-06.")
      expect(meeting.reload.organist_name).to be_nil
    end
  end
end
