require "rails_helper"

RSpec.describe "MCP create_meeting" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:date) { Date.new(2026, 12, 6) }

  before { host! "localhost" }

  def create_meeting(**arguments)
    mcp_call("create_meeting", date: "2026-12-06", meeting_type: "testimony_meeting", **arguments)
  end

  it "previews by default, answering as POST /api/v1/meetings does and creating nothing" do
    expect { create_meeting }.not_to change(::Meeting, :count)

    expect(mcp_result["isError"]).to be(false)
    content = mcp_result["structuredContent"]
    expect(content.keys).to eq(%w[dry_run changes meeting])
    expect(content["dry_run"]).to be(true)
    expect(content["changes"]).to eq([{ "action" => "create", "record" => "meeting", "before" => nil,
                                        "after" => { "date" => "2026-12-06", "meeting_type" => "testimony_meeting",
                                                     "scheduler" => user.name } }])
  end

  it "creates the meeting when dry_run is false, and logs it" do
    allow(::Rails.logger).to receive(:info).and_call_original

    expect { create_meeting(dry_run: false, scheduler: "unassigned") }.to change(::Meeting, :count).by(1)

    meeting = unit.meetings.find_by!(date: date)
    expect(mcp_result["structuredContent"]["dry_run"]).to be(false)
    expect(meeting).to have_attributes(meeting_type: "testimony_meeting", scheduler: nil)
    expect(::Rails.logger).to have_received(:info).with(
      "[write] via=mcp client=api_token:#{api_token.id} user_id=#{user.id} action=create meeting_id=#{meeting.id}"
    )
  end

  it "passes on a refusal for the assistant to explain" do
    unit.meetings.create!(date: date, meeting_type: :sacrament_meeting)
    create_meeting(dry_run: false)

    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to start_with("The ward already has a meeting on 2026-12-06 (sacrament_meeting)")
  end

  it "refuses a date that isn't real" do
    create_meeting(date: "2026-02-30")
    expect(mcp_error_text).to eq("2026-02-30 is not a real date. Use YYYY-MM-DD.")
  end

  [{ meeting_type: nil }, { meeting_type: "fast_sunday" }, { dry_run: "false" }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema, creating nothing" do
      arguments = { date: "2026-12-06", meeting_type: "testimony_meeting", dry_run: false }.merge(arguments).compact
      expect { mcp_call("create_meeting", **arguments) }.not_to change(::Meeting, :count)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to match(/\A(Invalid|Missing required) arguments/)
    end
  end

  context "with a read-only connection" do
    let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

    it "says how to allow changes, creating nothing" do
      expect { create_meeting(dry_run: false) }.not_to change(::Meeting, :count)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
    end
  end

  context "with a role that can't create meetings" do
    let(:user) { users(:sunny_program) }
    let(:api_token) { ::ApiToken.create!(user: user, name: "Old token").tap { it.update!(scopes: %w[read write]) } }

    it "is refused, creating nothing" do
      expect { create_meeting(dry_run: false) }.not_to change(::Meeting, :count)
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end

  context "with a music leader" do
    let(:user) { users(:sunny_music) }

    it "may create a meeting, unassigned" do
      expect { create_meeting(dry_run: false) }.to change(::Meeting, :count).by(1)
      expect(unit.meetings.find_by(date: date).scheduler).to be_nil
    end

    it "can't choose a scheduler, creating nothing" do
      expect { create_meeting(scheduler: "unassigned", dry_run: false) }.not_to change(::Meeting, :count)
      expect(mcp_result["isError"]).to be(true)
    end
  end
end
