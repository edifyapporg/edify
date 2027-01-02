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

    describe "a meeting's row" do
      def row(meeting)
        get meetings_path
        response.parsed_body.at_css("#meeting_#{meeting.id}")
      end

      def cells(meeting)
        row(meeting).css(".status-row > span").map { "#{it.at_css('[role=img]')['aria-label']} #{it.text.squish}" }
      end

      it "gives the year of a meeting in another year, and the weekday of one that isn't on a Sunday" do
        meeting = units(:sunny_hills).meetings.create!(date: Date.new(2040, 12, 25), meeting_type: :sacrament_meeting)

        expect(row(meeting).text.squish).to start_with("Tue 25 Dec 2040 Sacrament meeting")
      end

      it "links to the meeting's page and counts what each part still needs" do
        meeting = create_meeting_with_songs(Date.current + 7, :opening_hymn, :sacrament_hymn)
        meeting.talks.create!(speaker_name: "Smith, Jane")
        meeting.talks.create!(speaker_name: "Sister Jones")

        expect(row(meeting)["href"]).to eq(meeting_path(meeting))
        expect(cells(meeting)).to eq(["Done Talks", "Needs attention Music 2/3", "Needs attention Contributors 0/6"])
        expect(row(meeting).text.squish).to include("Jane S., Sister Jones")
      end

      it "shows a dash for the talks of a type that takes none, and no speakers line" do
        meeting = unit.meetings.create!(date: Date.current + 7, meeting_type: :testimony_meeting)

        expect(cells(meeting).first).to eq("Not applicable Talks")
        expect(row(meeting).text).not_to include("No speakers yet")
      end

      it "says who plans a conference, without any status" do
        meeting = unit.meetings.create!(date: Date.current + 7, meeting_type: :general_conference)

        expect(row(meeting).text.squish).to include("Planned by the Church")
        expect(row(meeting).at_css(".status-row, [role=img]")).to be_nil
      end

      it "lists a stake conference's speakers under who plans it, without any status" do
        meeting = unit.meetings.create!(date: Date.current + 7, meeting_type: :stake_conference)

        expect(row(meeting).text.squish).to include("Planned by the stake")
        expect(row(meeting).text).not_to include("No speakers yet")

        meeting.talks.create!(speaker_name: "Smith, Jane")

        expect(row(meeting).text.squish).to include("Planned by the stake Jane S.")
        expect(row(meeting).at_css(".status-row, [role=img]")).to be_nil
      end

      it "leaves out the scheduler and status of a meeting that is over, keeping its speakers" do
        meeting = unit.meetings.create!(date: Date.current - 7, meeting_type: :sacrament_meeting)
        meeting.talks.create!(speaker_name: "Smith, Jane")

        past = row(meeting)
        expect(past.at_css(".status-row, [role=img]")).to be_nil
        expect(past.text.squish).to include("Jane S.")
      end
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

  describe "choosing the scheduler" do
    let(:unit) { units(:sunny_hills) }
    let(:bishopric) { users(:sunny_bishopric) }
    let(:meeting) { unit.meetings.create!(date: Date.current + 14, meeting_type: :sacrament_meeting, scheduler: bishopric) }

    def create_meeting(scheduler_id)
      post meetings_path, params: { meeting: { date: (Date.current + 21).strftime("%m/%d/%Y"),
                                               meeting_type: "sacrament_meeting", scheduler_id: scheduler_id } }
      unit.meetings.find_by(date: Date.current + 21)
    end

    it "offers the scheduler to the bishopric and saves it" do
      get edit_meeting_path(meeting)
      expect(response.body).to include("meeting[scheduler_id]")

      patch meeting_path(meeting), params: { meeting: { scheduler_id: "" } }
      expect(meeting.reload.scheduler).to be_nil
    end

    context "with a clerk" do
      before { login_as users(:sunny_clerk), scope: :user }

      it "may choose the scheduler" do
        expect(create_meeting(bishopric.id).scheduler).to eq(bishopric)
      end
    end

    context "with a music leader" do
      before { login_as users(:sunny_music), scope: :user }

      it "shows the scheduler without offering a choice" do
        get edit_meeting_path(meeting)

        expect(response.body).not_to include("meeting[scheduler_id]")
        expect(response.body).to include(bishopric.name)
      end

      it "ignores a scheduler sent when creating a meeting, leaving it unassigned" do
        meeting = create_meeting(bishopric.id)

        expect(meeting).to be_present
        expect(meeting.scheduler).to be_nil
      end

      it "ignores a scheduler sent when changing a meeting, keeping its scheduler" do
        patch meeting_path(meeting), params: { meeting: { meeting_type: "testimony_meeting", scheduler_id: "" } }

        expect(meeting.reload).to have_attributes(meeting_type: "testimony_meeting", scheduler: bishopric)
      end
    end
  end
end
