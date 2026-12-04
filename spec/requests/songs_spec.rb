require "rails_helper"

# Adding or changing a song on the meetings page arrives as a Turbo stream request.
RSpec.describe "Songs" do
  let(:meeting) { meetings(:meeting_1) }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    login_as users(:sunny_music), scope: :user
    meeting.songs.create!(song_type: :opening_hymn, title: "Opening song")
    meeting.songs.create!(song_type: :closing_hymn, title: "Closing song")
  end

  def song_titles
    response.body.scan(/(Prelude|Opening|Closing|Postlude) song/).flatten
  end

  it "shows the meeting's songs again in program order when one is added" do
    post meeting_songs_path(meeting), params: { song: { song_type: "prelude", title: "Prelude song" } },
                                      headers: turbo_stream

    expect(response.body).to include(%(<turbo-stream action="update" target="meeting_#{meeting.id}_songs">))
    expect(song_titles).to eq(%w[Prelude Opening Closing])
  end

  it "moves a song to its new place in the program when its type changes" do
    closing = meeting.songs.find_by!(title: "Closing song")

    patch meeting_song_path(meeting, closing), params: { song: { song_type: "postlude", title: "Postlude song" } },
                                               headers: turbo_stream

    expect(song_titles).to eq(%w[Opening Postlude])
  end
end
