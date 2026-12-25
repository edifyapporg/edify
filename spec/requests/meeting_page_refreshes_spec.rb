require "rails_helper"

# Changes to meetings, talks and songs tell the unit's open meeting pages to refresh, whichever path made them: the web
# app, the JSON API or MCP. Previews save nothing, so they don't.
RSpec.describe "Meeting page refreshes" do
  include McpHelpers

  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }
  let(:api_token) { ::ApiToken.create!(user: users(:sunny_bishopric), name: "Spec token", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:json_headers) { auth.merge("Content-Type" => "application/json") }

  before do
    host! "localhost"
    meeting
  end

  def stream_name
    ::Turbo::StreamsChannel.send(:stream_name_from, ::RefreshesMeetingPages.stream_for(unit))
  end

  def refresh(content = a_string_including('action="refresh"'))
    have_enqueued_job(::Turbo::Streams::BroadcastStreamJob).with(stream_name, content: content).at_least(:once)
  end

  def no_refresh
    have_enqueued_job(::Turbo::Streams::BroadcastStreamJob).exactly(0).times
  end

  describe "from the web app" do
    before { login_as users(:sunny_bishopric), scope: :user }

    it "refreshes, marked with the request's id so the page that made the change skips it" do
      expect do
        post meeting_talks_path(meeting), params: { talk: { speaker_name: "Smith, Jane" } },
                                          headers: { "Accept" => "text/vnd.turbo-stream.html",
                                                     "X-Turbo-Request-Id" => "request-123" }
      end.to refresh(a_string_including('request-id="request-123"'))
    end
  end

  describe "from the API" do
    def add_talk(**params)
      post api_v1_meeting_talks_path("2027-01-31"), params: { speaker: "Smith, Jane", **params }.to_json,
                                                    headers: json_headers
    end

    it "refreshes when a change is committed" do
      expect { add_talk(dry_run: false) }.to refresh
      expect(response).to have_http_status(:created)
    end

    it "doesn't refresh for a preview" do
      expect { add_talk }.to no_refresh
      expect(response).to have_http_status(:ok)
    end
  end

  describe "from MCP" do
    def set_songs(**arguments)
      mcp_call("set_songs", date: "2027-01-31", songs: { opening_hymn: 2 }, **arguments)
    end

    it "refreshes when a change is committed" do
      expect { set_songs(dry_run: false) }.to refresh
      expect(mcp_result["isError"]).to be(false)
    end

    it "doesn't refresh for a preview" do
      expect { set_songs }.to no_refresh
      expect(mcp_result["isError"]).to be(false)
    end

    it "refreshes when a talk is moved to another meeting" do
      meeting.talks.create!(speaker_name: "Smith, Jane")
      unit.meetings.create!(date: Date.new(2027, 2, 7), meeting_type: :sacrament_meeting)

      expect do
        mcp_call("move_talk", date: "2027-01-31", position: 1, speaker: "Smith, Jane", new_date: "2027-02-07",
                              dry_run: false)
      end.to refresh
      expect(mcp_result["isError"]).to be(false)
    end
  end
end
