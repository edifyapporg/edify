require "rails_helper"

RSpec.describe "Meetings" do
  before { login_as users(:sunny_bishopric), scope: :user }

  describe "GET /meetings" do
    let(:unit) { units(:sunny_hills) }

    # The meetings list shows only meetings from today on.
    def create_meeting_with_songs(date, *song_types)
      unit.meetings.create!(date: date, meeting_type: :sacrament_meeting).tap do |meeting|
        song_types.each { |song_type| meeting.songs.create!(song_type: song_type, title: "#{song_type} song") }
      end
    end

    it "lists each meeting's songs in program order, prelude first" do
      create_meeting_with_songs(Date.current + 7, :closing_hymn, :prelude, :opening_hymn, :postlude)

      get meetings_path

      titles = response.body.scan(/(prelude|opening_hymn|closing_hymn|postlude) song/).flatten
      expect(titles).to eq(%w[prelude opening_hymn closing_hymn postlude])
    end

    it "loads the songs of every meeting on the page in one query" do
      create_meeting_with_songs(Date.current + 7, :opening_hymn, :closing_hymn)
      create_meeting_with_songs(Date.current + 14, :opening_hymn, :closing_hymn)
      create_meeting_with_songs(Date.current + 21, :prelude)

      songs_queries = []
      callback = ->(*, payload) { songs_queries << payload[:sql] if payload[:sql].include?('FROM "songs"') }
      ::ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get meetings_path }

      expect(response).to have_http_status(:ok)
      expect(songs_queries.size).to eq(1)
    end
  end

  # Deleting from the meetings page arrives as a Turbo stream request; these cover the HTML responses.
  describe "DELETE /meetings/:id" do
    it "returns to the meetings list after deleting a meeting without talks" do
      delete meeting_path(meetings(:meeting_1))

      expect(response).to redirect_to(meetings_url)
      expect(flash[:notice]).to eq("Meeting was successfully destroyed.")
    end

    it "returns to the meetings list with the reason when the meeting has talks" do
      delete meeting_path(meetings(:meeting_2))

      expect(response).to redirect_to(meetings_url)
      expect(flash[:alert]).to eq("This meeting has talks. Delete them before deleting the meeting.")
      expect(Meeting.exists?(meetings(:meeting_2).id)).to be(true)
    end

    %i[sunny_clerk sunny_music].each do |role_user|
      it "doesn't let #{role_user}, who can create meetings, delete one" do
        login_as users(role_user), scope: :user

        expect { delete meeting_path(meetings(:meeting_1)) }.not_to change(::Meeting, :count)
        expect(flash[:alert]).to be_present
      end
    end
  end
end
