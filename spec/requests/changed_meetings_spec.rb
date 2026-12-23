require "rails_helper"

# Each row of the meetings list carries what it needs to flash itself if its meeting changed since the user last
# viewed the list (MeetingsHelper#meeting_flash_data). The browser reports each view of the list (list_viewed). The browser flows are in spec/system/meetings_flash_on_return_spec.
RSpec.describe "Changed meetings on the meetings list" do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.current + 7, meeting_type: :sacrament_meeting) }
  let(:other) { unit.meetings.create!(date: Date.current + 14, meeting_type: :sacrament_meeting) }
  let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    login_as user, scope: :user
    meeting && other
    view_list
  end

  # Opening the list, as the browser does with the list on screen: fetching it, then reporting the view.
  def view_list
    get meetings_path
    patch list_viewed_meetings_path
  end

  def row(meeting)
    response.parsed_body.at_css("##{ActionView::RecordIdentifier.dom_id(meeting)}")
  end

  # The meetings whose rows show a change since the previous view of the list, as the browser compares them.
  def changed_rows
    get meetings_path
    changed = response.parsed_body.css("a[data-controller=highlight]")
                      .select { it["data-highlight-created-value"].to_f > it["data-highlight-since-value"].to_f }
                      .pluck("id")
    patch list_viewed_meetings_path
    changed
  end

  def row_id(meeting)
    ActionView::RecordIdentifier.dom_id(meeting)
  end

  it "gives each row its meeting's last change, the previous view of the list and five minutes" do
    previous = user.reload.meetings_list_last_viewed_at

    get meetings_path

    expect(row(meeting)["data-highlight-created-value"].to_f).to eq(meeting.reload.updated_at.to_f)
    expect(row(meeting)["data-highlight-since-value"].to_f).to eq(previous.to_f)
    expect(row(meeting)["data-highlight-window-value"]).to eq("300")
  end

  it "gives the first view no earlier one, so nothing shows as changed, and records the view" do
    user.update_column(:meetings_list_last_viewed_at, nil)

    expect(changed_rows).to be_empty
    expect(user.reload.meetings_list_last_viewed_at).to be_within(1.second).of(Time.current)
  end

  it "shows a meeting whose talk was added as changed, once" do
    post meeting_talks_path(meeting), params: { talk: { speaker_name: "Smith, Jane" } }, headers: stream_headers

    expect(changed_rows).to eq([row_id(meeting)])
    expect(changed_rows).to be_empty
  end

  it "shows a meeting whose talk was changed, reordered or removed as changed" do
    talk = meeting.talks.create!(speaker_name: "Smith, Jane")
    second = meeting.talks.create!(speaker_name: "Lee, Ann")
    view_list

    patch meeting_talk_path(meeting, talk), params: { talk: { topic: "Hope" } }, headers: stream_headers
    expect(changed_rows).to eq([row_id(meeting)])

    patch move_meeting_talk_path(meeting, second), params: { position: 1 }, as: :json
    expect(response).to have_http_status(:ok)
    expect(changed_rows).to eq([row_id(meeting)])

    delete meeting_talk_path(meeting, talk), headers: stream_headers
    expect(changed_rows).to eq([row_id(meeting)])
  end

  it "shows both meetings as changed when a talk moves between them, and again when the move is undone" do
    talk = meeting.talks.create!(speaker_name: "Smith, Jane")
    view_list

    patch reschedule_meeting_talk_path(meeting, talk), params: { new_meeting_id: other.id }
    expect(changed_rows).to contain_exactly(row_id(meeting), row_id(other))

    patch reschedule_meeting_talk_path(other, talk), params: { new_meeting_id: meeting.id, undo: true }
    expect(changed_rows).to contain_exactly(row_id(meeting), row_id(other))
  end

  it "shows a meeting whose details, program or music were saved as changed" do
    patch meeting_path(meeting), params: { meeting: { meeting_type: "testimony_meeting" } }, headers: stream_headers
    expect(changed_rows).to eq([row_id(meeting)])

    patch update_contributors_meeting_path(meeting), params: { meeting: { presider_name: "Example, Presider" } },
                                                     headers: stream_headers
    expect(changed_rows).to eq([row_id(meeting)])

    patch update_music_meeting_path(meeting), params: { songs: { opening_hymn: ["2"] } }, headers: stream_headers
    expect(changed_rows).to eq([row_id(meeting)])
  end

  it "doesn't show a meeting whose change was refused as changed" do
    patch update_music_meeting_path(meeting), params: { songs: { opening_hymn: ["9999"] } }

    expect(changed_rows).to be_empty
  end

  it "shows a meeting someone else changed, as through the API, as changed" do
    meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")

    expect(changed_rows).to eq([row_id(meeting)])
  end

  it "counts a view only when the browser reports one, which a prefetch or a hidden list never does" do
    post meeting_talks_path(meeting), params: { talk: { speaker_name: "Smith, Jane" } }, headers: stream_headers

    expect { get meetings_path, headers: { "X-Sec-Purpose" => "prefetch" } }
      .not_to(change { user.reload.meetings_list_last_viewed_at })
    expect { get meeting_path(meeting) }.not_to(change { user.reload.meetings_list_last_viewed_at })
    expect(changed_rows).to eq([row_id(meeting)])
  end

  it "records the view when the browser reports it" do
    user.update_column(:meetings_list_last_viewed_at, 1.hour.ago)

    patch list_viewed_meetings_path

    expect(response).to have_http_status(:no_content)
    expect(user.reload.meetings_list_last_viewed_at).to be_within(1.second).of(Time.current)
  end

  it "keeps the list out of Turbo's cache, so going back fetches it again" do
    get meetings_path

    expect(response.parsed_body.at_css("meta[name=turbo-cache-control]")["content"]).to eq("no-cache")
  end
end
