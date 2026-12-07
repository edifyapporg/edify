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
  describe "GET /meetings/:id for a meeting that doesn't exist" do
    let(:missing_id) { ::Meeting.maximum(:id).to_i + 1 }

    it "says the meeting no longer exists, without a notice or a redirect" do
      get meeting_path(missing_id)

      expect(response).to have_http_status(:not_found)
      expect(response.body).to include("This meeting no longer exists.")
      expect(flash).to be_empty
    end

    it "treats another unit's meeting the same way" do
      other = units(:pleasant_forest).meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting)

      get meeting_path(other)

      expect(response).to have_http_status(:not_found)
      expect(response.body).not_to include(other.date.to_s)
    end

    it "is still not found for other actions" do
      expect { get edit_meeting_path(missing_id) }.to raise_error(::ActiveRecord::RecordNotFound)
    end
  end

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
  end
end
