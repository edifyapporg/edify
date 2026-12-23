require "rails_helper"

# The meetings list flashes the rows of the meetings changed, by anyone, since the user last viewed it, if changed in
# the last five minutes (MeetingsController#changed_meeting_ids).
RSpec.describe "Changed meetings on the meetings list" do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.current + 7, meeting_type: :sacrament_meeting) }
  let(:other) { unit.meetings.create!(date: Date.current + 14, meeting_type: :sacrament_meeting) }
  let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    login_as user, scope: :user
    meeting && other
    get meetings_path
  end

  def flashing_rows
    get meetings_path
    response.parsed_body.css("a[data-controller=highlight]").pluck("id")
  end

  def row_id(meeting)
    ActionView::RecordIdentifier.dom_id(meeting)
  end

  it "flashes nothing on the first view, and records when the list was viewed" do
    user.update_column(:meetings_list_last_viewed_at, nil)

    freeze_time do
      expect(flashing_rows).to be_empty
      expect(user.reload.meetings_list_last_viewed_at).to eq(Time.current)
    end
  end

  it "flashes a meeting whose talk was added, once" do
    post meeting_talks_path(meeting), params: { talk: { speaker_name: "Smith, Jane" } }, headers: stream_headers

    expect(flashing_rows).to eq([row_id(meeting)])
    expect(flashing_rows).to be_empty
  end

  it "flashes a meeting whose talk was changed, reordered or removed" do
    talk = meeting.talks.create!(speaker_name: "Smith, Jane")
    second = meeting.talks.create!(speaker_name: "Lee, Ann")
    get meetings_path

    patch meeting_talk_path(meeting, talk), params: { talk: { topic: "Hope" } }, headers: stream_headers
    expect(flashing_rows).to eq([row_id(meeting)])

    patch move_meeting_talk_path(meeting, second), params: { position: 1 }, as: :json
    expect(response).to have_http_status(:ok)
    expect(flashing_rows).to eq([row_id(meeting)])

    delete meeting_talk_path(meeting, talk), headers: stream_headers
    expect(flashing_rows).to eq([row_id(meeting)])
  end

  it "flashes both meetings when a talk moves between them, and again when the move is undone" do
    talk = meeting.talks.create!(speaker_name: "Smith, Jane")
    get meetings_path

    patch reschedule_meeting_talk_path(meeting, talk), params: { new_meeting_id: other.id }
    expect(flashing_rows).to contain_exactly(row_id(meeting), row_id(other))

    patch reschedule_meeting_talk_path(other, talk), params: { new_meeting_id: meeting.id, undo: true }
    expect(flashing_rows).to contain_exactly(row_id(meeting), row_id(other))
  end

  it "flashes a meeting whose details, program or music were saved" do
    patch meeting_path(meeting), params: { meeting: { meeting_type: "testimony_meeting" } }, headers: stream_headers
    expect(flashing_rows).to eq([row_id(meeting)])

    patch update_contributors_meeting_path(meeting), params: { meeting: { presider_name: "Example, Presider" } },
                                                     headers: stream_headers
    expect(flashing_rows).to eq([row_id(meeting)])

    patch update_music_meeting_path(meeting), params: { songs: { opening_hymn: ["2"] } }, headers: stream_headers
    expect(flashing_rows).to eq([row_id(meeting)])
  end

  it "doesn't flash a meeting whose change was refused" do
    patch update_music_meeting_path(meeting), params: { songs: { opening_hymn: ["9999"] } }

    expect(flashing_rows).to be_empty
  end

  it "flashes a meeting someone else changed, as through the API" do
    meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")

    expect(flashing_rows).to eq([row_id(meeting)])
  end

  it "doesn't flash a change made more than five minutes ago" do
    unit.meetings.update_all(updated_at: 1.hour.ago)
    travel_to(10.minutes.ago) { get meetings_path }
    travel_to(6.minutes.ago) { meeting.talks.create!(speaker_name: "Smith, Jane") }
    other.talks.create!(speaker_name: "Lee, Ann")

    expect(flashing_rows).to eq([row_id(other)])
  end

  it "leaves the changes for the visit when the list is only prefetched" do
    post meeting_talks_path(meeting), params: { talk: { speaker_name: "Smith, Jane" } }, headers: stream_headers

    get meetings_path, headers: { "X-Sec-Purpose" => "prefetch" }
    expect(response.parsed_body.css("a[data-controller=highlight]").pluck("id")).to eq([row_id(meeting)])

    expect(flashing_rows).to eq([row_id(meeting)])
  end

  it "keeps the list out of Turbo's cache, so going back fetches it again" do
    expect(response.parsed_body.at_css("meta[name=turbo-cache-control]")["content"]).to eq("no-cache")
  end
end
