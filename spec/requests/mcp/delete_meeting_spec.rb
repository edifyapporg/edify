require "rails_helper"

RSpec.describe "MCP delete_meeting" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let!(:meeting) do
    unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting).tap do |m|
      m.songs.create!(song_type: :closing_hymn, title: "Abide with Me #166")
    end
  end

  before { host! "localhost" }

  it "previews by default, answering as DELETE /api/v1/meetings/:date does and deleting nothing" do
    mcp_call("delete_meeting", date: "2026-12-06")

    expect(mcp_result["isError"]).to be(false)
    content = mcp_result["structuredContent"]
    expect(content).to include("dry_run" => true, "meeting" => nil)
    expect(content["changes"].pluck("action", "record")).to eq([%w[destroy meeting], %w[destroy song]])
    expect(::Meeting.exists?(meeting.id)).to be(true)
  end

  it "deletes the meeting and its songs when dry_run is false, and logs it" do
    allow(::Rails.logger).to receive(:info).and_call_original

    expect { mcp_call("delete_meeting", date: "2026-12-06", dry_run: false) }.to change(::Song, :count).by(-1)

    expect(::Meeting.exists?(meeting.id)).to be(false)
    expect(::Rails.logger).to have_received(:info).with(
      "[write] via=mcp client=api_token:#{api_token.id} user_id=#{user.id} action=destroy meeting_id=#{meeting.id}"
    )
  end

  it "passes on a refusal for the assistant to explain" do
    meeting.talks.create!(speaker_name: "Smith, Jane")

    mcp_call("delete_meeting", date: "2026-12-06", dry_run: false)

    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to start_with("The meeting on 2026-12-06 has 1 talk, so it can't be deleted.")
    expect(::Meeting.exists?(meeting.id)).to be(true)
  end

  it "refuses a date with no meeting" do
    mcp_call("delete_meeting", date: "2026-12-13", dry_run: false)
    expect(mcp_error_text).to eq("The ward has no meeting on 2026-12-13.")
  end

  [{ dry_run: "false" }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema, deleting nothing" do
      mcp_call("delete_meeting", date: "2026-12-06", dry_run: false, **arguments)
      expect(mcp_error_text).to match(/\AInvalid arguments/)
      expect(::Meeting.exists?(meeting.id)).to be(true)
    end
  end

  context "with a read-only connection" do
    let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

    it "says how to allow changes, deleting nothing" do
      mcp_call("delete_meeting", date: "2026-12-06", dry_run: false)
      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
      expect(::Meeting.exists?(meeting.id)).to be(true)
    end
  end

  context "with a clerk" do
    let(:user) { users(:sunny_clerk) }

    it "deletes the meeting" do
      mcp_call("delete_meeting", date: "2026-12-06", dry_run: false)
      expect(mcp_result["isError"]).to be(false)
      expect(::Meeting.exists?(meeting.id)).to be(false)
    end
  end

  context "with a music leader, who can create meetings but not delete them" do
    let(:user) { users(:sunny_music) }

    it "is refused, deleting nothing" do
      mcp_call("delete_meeting", date: "2026-12-06", dry_run: false)
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
      expect(::Meeting.exists?(meeting.id)).to be(true)
    end
  end
end
