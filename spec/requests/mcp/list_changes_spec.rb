require "rails_helper"

RSpec.describe "MCP list_changes" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "My private script", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:content) { mcp_result["structuredContent"] }
  let(:changes) { content["changes"] }
  let!(:meeting) { create_meeting("2027-02-07") }

  around { |example| travel_to(Time.utc(2027, 1, 10, 18)) { example.run } }

  before do
    host! "localhost"
    PaperTrail::Version.delete_all
  end

  def create_meeting(date, in_unit: unit)
    in_unit.meetings.create!(date: date, meeting_type: :sacrament_meeting)
  end

  # Makes changes as a person using an app, or the website.
  def as(person, via: "web", client: nil, &)
    PaperTrail.request(whodunnit: person&.id&.to_s, controller_info: { via: via, client: client }, &)
  end

  it "gives each change, newest first, with who made it and only what changed" do
    as(users(:sunny_clerk)) { meeting.update!(organist_name: "Park, Joy", scheduler: user) }
    travel 1.minute
    talk = as(user) { meeting.talks.create!(speaker_name: "Lee, Ann", topic: "Hope") }
    travel 1.minute
    as(user) { talk.update!(topic: "Faith") }
    travel 1.minute
    as(user) { talk.destroy! }

    mcp_call("list_changes")

    common = { "changed_by" => user.name, "via" => "web", "app" => nil, "date" => "2027-02-07", "name" => "Lee, Ann",
               "record" => "talk" }
    expect(mcp_result["isError"]).to be(false)
    expect(content.except("changes"))
      .to eq("since" => "2027-01-03T18:03:00Z", "date" => nil, "limit" => 50, "total" => 4)
    expect(changes).to eq(
      [
        { **common, "changed_at" => "2027-01-10T18:03:00Z", "action" => "destroy", "after" => nil,
                    "before" => { "date" => "2027-02-07", "position" => 1, "speaker" => "Lee, Ann",
                                  "topic" => "Faith" } },
        { **common, "changed_at" => "2027-01-10T18:02:00Z", "action" => "update",
                    "before" => { "topic" => "Hope" }, "after" => { "topic" => "Faith" } },
        { **common, "changed_at" => "2027-01-10T18:01:00Z", "action" => "create", "before" => nil,
                    "after" => { "date" => "2027-02-07", "position" => 1, "speaker" => "Lee, Ann",
                                 "topic" => "Hope" } },
        { "changed_at" => "2027-01-10T18:00:00Z", "changed_by" => users(:sunny_clerk).name, "via" => "web",
          "app" => nil, "action" => "update", "record" => "meeting", "date" => "2027-02-07", "name" => nil,
          "before" => { "organist" => nil, "scheduler" => nil },
          "after" => { "organist" => "Park, Joy", "scheduler" => user.name } },
      ]
    )
  end

  it "shows a talk moved to another meeting as one change, under either date" do
    create_meeting("2027-02-14")
    meeting.talks.create!(speaker_name: "Lee, Ann")
    PaperTrail::Version.delete_all
    mcp_call("move_talk", date: "2027-02-07", position: 1, speaker: "Lee, Ann", new_date: "2027-02-14", dry_run: false)

    ["2027-02-07", "2027-02-14"].each do |date|
      mcp_call("list_changes", date: date)
      expect(mcp_result["structuredContent"]["changes"].map { it.slice("date", "before", "after") })
        .to eq([{ "date" => "2027-02-14", "before" => { "date" => "2027-02-07" },
                  "after" => { "date" => "2027-02-14" } }])
    end
    mcp_call("list_changes", date: "2027-02-21")
    expect(mcp_result["structuredContent"]).to include("total" => 0, "changes" => [])
  end

  it "shows a talk reordered as one change, without the talks that shift" do
    talks = ["Lee, Ann", "Park, Joy", "Hill, Sam"].map { |name| meeting.talks.create!(speaker_name: name) }
    PaperTrail::Version.delete_all
    as(user) { talks.last.insert_at(1) }

    mcp_call("list_changes")

    expect(changes.map { it.slice("name", "before", "after") })
      .to eq([{ "name" => "Hill, Sam", "before" => { "position" => 3 }, "after" => { "position" => 1 } }])
  end

  it "shows songs, and what was in a meeting deleted since" do
    as(user) do
      meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")
      meeting.reload.destroy!
    end

    mcp_call("list_changes", date: "2027-02-07")

    expect(changes.map { it.values_at("action", "record", "date", "name") }).to contain_exactly(
      ["create", "song", "2027-02-07", "The Spirit of God #2"],
      ["destroy", "song", "2027-02-07", "The Spirit of God #2"],
      ["destroy", "meeting", "2027-02-07", nil]
    )
  end

  it "names a connected app, but not an API token or a deleted user" do
    app = OauthApplication.create!(name: "Claude", redirect_uri: "https://claude.ai/callback", confidential: false)
    as(user, via: "mcp", client: app.uid) { meeting.update!(organist_name: "Park, Joy") }
    as(user, via: "mcp", client: "api_token:#{api_token.id}") { meeting.update!(organist_name: "Lee, Ann") }
    PaperTrail.request(whodunnit: "0") { meeting.update!(organist_name: nil) }

    mcp_call("list_changes")

    expect(changes.map { it.values_at("changed_by", "via", "app") })
      .to eq([[nil, nil, nil], [user.name, "mcp", nil], [user.name, "mcp", "Claude"]])
    expect(response.body).not_to include("My private script", "api_token:")
  end

  it "leaves out changes to nothing leaders see, and other wards" do
    talk = meeting.talks.create!(speaker_name: "Lee, Ann")
    PaperTrail::Version.delete_all
    talk.update_column(:member_id, nil)
    talk.versions.create!(event: "update", object: talk.attributes, object_changes: { "member_id" => [nil, 5] })
    create_meeting("2027-02-07", in_unit: units(:pleasant_forest)).talks.create!(speaker_name: "Other, Ward")

    mcp_call("list_changes")

    expect(content).to include("total" => 0, "changes" => [])
  end

  it "starts from the time given, with its offset, or the start of a date in UTC" do
    ["2027-01-09T23:59:59Z", "2027-01-10T06:59:00Z", "2027-01-10T07:00:00Z"].each_with_index do |time, index|
      meeting.update!(organist_name: "Organist, #{index}")
      meeting.versions.last.update!(created_at: time)
    end

    mcp_call("list_changes", since: "2027-01-10T00:00:00-07:00")
    expect(mcp_result["structuredContent"]).to include("since" => "2027-01-10T07:00:00Z", "total" => 1)

    mcp_call("list_changes", since: "2027-01-10")
    expect(mcp_result["structuredContent"]).to include("since" => "2027-01-10T00:00:00Z", "total" => 2)
  end

  it "counts every match beyond the limit" do
    3.times { |index| meeting.talks.create!(speaker_name: "Speaker, #{index}") }
    mcp_call("list_changes", limit: 1)
    expect(content).to include("total" => 3)
    expect(changes.pluck("name")).to eq(["Speaker, 2"])
  end

  it "refuses dates and times that aren't real" do
    mcp_call("list_changes", since: "2027-02-30")
    expect(mcp_error_text).to eq("2027-02-30 is not a real date or time.")
    mcp_call("list_changes", since: "2027-01-10T25:00:00Z")
    expect(mcp_error_text).to eq("2027-01-10T25:00:00Z is not a real date or time.")
    mcp_call("list_changes", date: "2027-02-30")
    expect(mcp_error_text).to eq("2027-02-30 is not a real date. Use YYYY-MM-DD.")
  end

  [{ since: "Sunday" }, { since: "2027-01-10T00:00:00" }, { limit: 0 }, { unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("list_changes", **arguments)
      expect(mcp_error_text).to start_with("Invalid arguments")
    end
  end

  context "with a music role, which sees meetings but not who changed them" do
    let(:user) { users(:sunny_music) }

    it "answers with a tool error" do
      mcp_call("list_changes")
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end
end
