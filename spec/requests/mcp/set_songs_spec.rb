require "rails_helper"

RSpec.describe "MCP set_songs" do
  include McpHelpers

  let(:user) { users(:sunny_music) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:meeting) { unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting) }

  before do
    host! "localhost"
    meeting.songs.create!(song_type: :prelude, title: "Prelude in C")
  end

  def stored_songs
    meeting.songs.reload.map { [it.song_type, it.title] }
  end

  it "previews by default, answering as the API does and changing nothing" do
    mcp_call("set_songs", date: "2026-12-06", songs: { opening_hymn: 2, prelude: nil })

    expect(mcp_result["isError"]).to be(false)
    expect(mcp_result["structuredContent"]["changes"].pluck("action", "after"))
      .to contain_exactly(["create", { "song_type" => "opening_hymn", "title" => "The Spirit of God #2" }],
                          ["destroy", nil])
    expect(stored_songs).to eq([["prelude", "Prelude in C"]])
  end

  it "saves the songs when dry_run is false" do
    mcp_call("set_songs", date: "2026-12-06", songs: { opening_hymn: 2, prelude: nil }, dry_run: false)
    expect(stored_songs).to eq([["opening_hymn", "The Spirit of God #2"]])
  end

  it "answers with the meeting as saved, without the songs it removed" do
    mcp_call("set_songs", date: "2026-12-06", songs: { prelude: nil }, dry_run: false)

    expect(mcp_result["structuredContent"]["changes"].pluck("action")).to eq(["destroy"])
    expect(mcp_result["structuredContent"]["meeting"]["songs"]).to eq([])
  end

  it "takes a list for several songs of one type" do
    mcp_call("set_songs", date: "2026-12-06", songs: { prelude: ["Prelude in C", 2] }, dry_run: false)
    expect(stored_songs).to contain_exactly(["prelude", "Prelude in C"], ["prelude", "The Spirit of God #2"])
  end

  it "stores a congregational hymn's title with its number, reporting the match, but not a musical number's" do
    mcp_call("set_songs", date: "2026-12-06", songs: { closing_hymn: "how firm a foundation",
                                                       musical_number: "How Firm a Foundation" })

    expect(mcp_result["structuredContent"]["changes"].map { it.values_at("after", "hymn_match") }).to contain_exactly(
      [{ "song_type" => "closing_hymn", "title" => "How Firm a Foundation #85" }, "one"],
      [{ "song_type" => "musical_number", "title" => "How Firm a Foundation" }, nil]
    )
  end

  it "takes a hymn number written with #" do
    mcp_call("set_songs", date: "2026-12-06", songs: { opening_hymn: "#2" }, dry_run: false)
    expect(stored_songs).to include(["opening_hymn", "The Spirit of God #2"])
  end

  it "refuses a number written with # that isn't a hymn, changing nothing" do
    mcp_call("set_songs", date: "2026-12-06", songs: { opening_hymn: "#999" }, dry_run: false)
    expect(mcp_error_text).to eq("opening_hymn: 999 isn't a hymn number. Give the song's title instead.")
    expect(stored_songs).to eq([["prelude", "Prelude in C"]])
  end

  it "passes on a refusal for the assistant to explain" do
    mcp_call("set_songs", date: "2026-12-06", songs: { closing_hymn: 9999 }, dry_run: false)
    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to eq("closing_hymn: 9999 isn't a hymn number. Give the song's title instead.")
  end

  [
    { songs: {} }, { songs: { opening_hym: 2 } }, { songs: { prelude: [[2]] } }, { songs: { opening_hymn: 2 }, unit_id: 2 },
  ].each do |arguments|
    it "refuses #{arguments} by its schema, changing nothing" do
      mcp_call("set_songs", date: "2026-12-06", dry_run: false, **arguments)
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to match(/\A(Invalid|Missing required) arguments/)
      expect(stored_songs).to eq([["prelude", "Prelude in C"]])
    end
  end

  context "with a clerk, whose role can't change songs" do
    let(:user) { users(:sunny_clerk) }
    let(:api_token) { ::ApiToken.create!(user: user, name: "Old token").tap { it.update!(scopes: %w[read write]) } }

    it "is refused, changing nothing" do
      mcp_call("set_songs", date: "2026-12-06", songs: { prelude: nil }, dry_run: false)
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
      expect(stored_songs).to eq([["prelude", "Prelude in C"]])
    end
  end
end
