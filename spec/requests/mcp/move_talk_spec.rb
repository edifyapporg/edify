require "rails_helper"

RSpec.describe "MCP move_talk" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:content) { mcp_result["structuredContent"] }
  let!(:meeting) do
    units(:sunny_hills).meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting).tap do |m|
      %w[Alpha Bravo Charlie].each { m.talks.create!(speaker_name: "#{it}, Speaker") }
    end
  end

  before { host! "localhost" }

  def move_talk(**arguments)
    mcp_call("move_talk", date: "2026-12-06", position: 3, speaker: "Charlie, Speaker", new_position: 1, **arguments)
  end

  def speakers
    meeting.talks.reload.map(&:speaker_name)
  end

  it "previews by default, answering as the API does with the new order, and saves nothing" do
    move_talk

    expect(mcp_result["isError"]).to be(false)
    expect(content.keys).to eq(%w[dry_run changes meeting])
    expect(content["meeting"]["talks"].pluck("speaker")).to eq(["Charlie, Speaker", "Alpha, Speaker", "Bravo, Speaker"])
    expect(speakers.first).to eq("Alpha, Speaker")
  end

  it "moves the talk when dry_run is false, and logs it" do
    allow(::Rails.logger).to receive(:info).and_call_original

    move_talk(dry_run: false)

    expect(mcp_result["isError"]).to be(false)
    expect(speakers).to eq(["Charlie, Speaker", "Alpha, Speaker", "Bravo, Speaker"])
    expect(::Rails.logger).to have_received(:info).with(a_string_starting_with("[write] via=mcp"))
  end

  it "moves a talk to another meeting in one call" do
    other = units(:sunny_hills).meetings.create!(date: Date.new(2026, 12, 13), meeting_type: :sacrament_meeting)
    other.talks.create!(speaker_name: "Delta, Speaker")

    mcp_call("move_talk", date: "2026-12-06", position: 1, speaker: "Alpha, Speaker", new_date: "2026-12-13",
                          dry_run: false)

    expect(mcp_result["isError"]).to be(false)
    expect(content["meeting"]["date"]).to eq("2026-12-13")
    expect(other.talks.reload.map(&:speaker_name)).to eq(["Delta, Speaker", "Alpha, Speaker"])
    expect(speakers).to eq(["Bravo, Speaker", "Charlie, Speaker"])
  end

  it "says when new_date isn't a real date" do
    move_talk(new_date: "2026-02-30")
    expect(mcp_error_text).to eq("2026-02-30 is not a real date. Use YYYY-MM-DD.")
  end

  it "says when someone else is in that position now" do
    move_talk(speaker: "Bravo, Speaker")

    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to start_with("Position 3 is Charlie, Speaker's talk, not Bravo, Speaker's.")
  end

  it "refuses a new position past the last talk" do
    move_talk(new_position: 5)
    expect(mcp_error_text).to eq("new_position must be a whole number from 1 to 3, the number of talks in the meeting.")
  end

  [{ new_position: 0 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      move_talk(**arguments)
      expect(mcp_error_text).to match(/\AInvalid arguments/)
    end
  end

  context "with a music leader" do
    let(:user) { users(:sunny_music) }

    it "is not allowed, as in the web app" do
      move_talk(dry_run: false)

      expect(mcp_result["isError"]).to be(true)
      expect(speakers.first).to eq("Alpha, Speaker")
    end
  end
end
