require "rails_helper"

RSpec.describe "MCP talk tools" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:meeting) { unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting) }

  before do
    host! "localhost"
    meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude")
    meeting.talks.create!(speaker_name: "Jones, Sam")
  end

  def program
    meeting.talks.reload.map { [it.position, it.speaker_name, it.topic] }
  end

  describe "add_talk" do
    it "previews by default, answering as the API does and adding nothing" do
      expect { mcp_call("add_talk", date: "2026-12-06", speaker: "Bartell, Randal") }.not_to change(::Talk, :count)

      expect(mcp_result["isError"]).to be(false)
      expect(mcp_result["structuredContent"]["changes"]).to eq(
        [{ "action" => "create", "record" => "talk", "before" => nil, "member_match" => "one",
           "after" => { "position" => 3, "speaker" => "Bartell, Randal", "purpose" => nil, "topic" => nil } }]
      )
    end

    it "adds the talk when dry_run is false, and logs it" do
      allow(::Rails.logger).to receive(:info).and_call_original

      mcp_call("add_talk", date: "2026-12-06", speaker: "Bartell, Randal", topic: "Hope", dry_run: false)

      expect(program.last).to eq([3, "Bartell, Randal", "Hope"])
      expect(::Rails.logger).to have_received(:info).with(/\A\[write\] via=mcp client=api_token:\d+ .* action=create/)
    end

    it "says to create the meeting first when the date has none" do
      mcp_call("add_talk", date: "2026-12-13", speaker: "Bartell, Randal", dry_run: false)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to eq("The ward has no meeting on 2026-12-13. Create the meeting first, with its " \
                                   "meeting type.")
    end
  end

  describe "update_talk" do
    it "changes only the fields given, emptying one set to an empty string" do
      mcp_call("update_talk", date: "2026-12-06", position: 1, speaker: "Smith, Jane", topic: "", dry_run: false)

      expect(mcp_result["isError"]).to be(false)
      expect(program.first).to eq([1, "Smith, Jane", nil])
    end

    it "refuses a stale view, naming the talk now in that position" do
      mcp_call("update_talk", date: "2026-12-06", position: 2, speaker: "Smith, Jane", topic: "Hope", dry_run: false)

      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to start_with("Position 2 is Jones, Sam's talk, not Smith, Jane's.")
      expect(program.last).to eq([2, "Jones, Sam", nil])
    end
  end

  describe "remove_talk" do
    it "previews the removal and the new order, deleting nothing" do
      mcp_call("remove_talk", date: "2026-12-06", position: 1, speaker: "Smith, Jane")

      expect(mcp_result["structuredContent"].dig("meeting", "talks").pluck("position", "speaker"))
        .to eq([[1, "Jones, Sam"]])
      expect(program.size).to eq(2)
    end

    it "deletes the talk when dry_run is false, moving the later talks up" do
      mcp_call("remove_talk", date: "2026-12-06", position: 1, speaker: "Smith, Jane", dry_run: false)
      expect(program).to eq([[1, "Jones, Sam", nil]])
    end
  end

  [
    ["add_talk", { speaker: "Lee, Ann", unit_id: 2 }],
    ["update_talk", { position: 0, speaker: "Smith, Jane" }],
    ["remove_talk", { position: 1 }],
  ].each do |tool, arguments|
    it "refuses #{tool} with #{arguments} by its schema" do
      mcp_call(tool, date: "2026-12-06", dry_run: false, **arguments)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to match(/\A(Invalid|Missing required) arguments/)
      expect(program.size).to eq(2)
    end
  end

  context "with a read-only connection" do
    let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

    it "says how to allow changes, changing nothing" do
      mcp_call("remove_talk", date: "2026-12-06", position: 1, speaker: "Smith, Jane", dry_run: false)
      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
      expect(program.size).to eq(2)
    end
  end

  context "with a music leader, who can write songs but not talks" do
    let(:user) { users(:sunny_music) }

    it "is refused, changing nothing" do
      mcp_call("remove_talk", date: "2026-12-06", position: 1, speaker: "Smith, Jane", dry_run: false)
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
      expect(program.size).to eq(2)
    end
  end
end
