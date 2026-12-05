require "rails_helper"

# Who can change talks and meetings in the web app. Clerks keep the ward's speaker records, so they plan talks and
# create, edit and delete meetings alongside the bishopric. Songs stay with the bishopric and music leaders, who can
# create a meeting for its hymns but not delete one.
RSpec.describe "Role permissions for talks and meetings" do
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting) }
  let!(:talk) { meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude") }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }

  def add_talk
    post meeting_talks_path(meeting), params: { talk: { speaker_name: "Jones, Sam", topic: "Faith" } }, headers: turbo_stream
  end

  context "with a clerk" do
    before { login_as users(:sunny_clerk), scope: :user }

    it "adds, changes, moves and removes talks" do
      second = meeting.talks.create!(speaker_name: "Lee, Ann")

      expect { add_talk }.to change(meeting.talks, :count).by(1)
      patch meeting_talk_path(meeting, talk), params: { talk: { topic: "Hope" } }, headers: turbo_stream
      expect(talk.reload.topic).to eq("Hope")
      patch move_meeting_talk_path(meeting, second), params: { position: 1 }, as: :json
      expect(response).to have_http_status(:ok)
      expect(second.reload.position).to eq(1)
      expect { delete meeting_talk_path(meeting, talk), headers: turbo_stream }.to change(meeting.talks, :count).by(-1)
    end

    it "sees when a speaker last spoke while adding a talk" do
      get speaker_last_spoke_unit_path, params: { name: "Barrows, Kenneth", date: "2022-05-15" }, headers: turbo_stream
      expect(response.body).to include("Previously spoke about 1 month before this meeting")
    end

    it "creates and edits meetings, leaving the scheduler unassigned" do
      get new_meeting_path
      expect(response.parsed_body.at_css("select[name='meeting[scheduler_id]'] option[selected]")["value"]).to eq("")

      expect do
        post meetings_path, params: { meeting: { date: "2026-12-13", meeting_type: "sacrament_meeting", scheduler_id: "" } }
      end.to change(unit.meetings, :count).by(1)

      patch meeting_path(meeting), params: { meeting: { meeting_type: "testimony_meeting" } }
      expect(meeting.reload).to be_testimony_meeting
    end

    it "deletes a meeting without talks, but not one with talks" do
      empty = unit.meetings.create!(date: Date.new(2026, 12, 20), meeting_type: :sacrament_meeting)

      expect { delete meeting_path(empty) }.to change(::Meeting, :count).by(-1)
      expect { delete meeting_path(meeting) }.not_to change(::Meeting, :count)
      expect(flash[:alert]).to eq("This meeting has talks. Delete them before deleting the meeting.")
    end

    it "can't change songs" do
      expect { post meeting_songs_path(meeting), params: { song: { song_type: "opening_hymn", title: "Hymn" } } }
        .not_to change(::Song, :count)
    end
  end

  context "with a music leader" do
    before { login_as users(:sunny_music), scope: :user }

    it "can't change talks" do
      expect { add_talk }.not_to change(::Talk, :count)
      patch meeting_talk_path(meeting, talk), params: { talk: { topic: "Hope" } }, headers: turbo_stream
      expect { delete meeting_talk_path(meeting, talk) }.not_to change(::Talk, :count)
      expect(talk.reload.topic).to eq("Gratitude")
    end

    it "can't delete a meeting" do
      empty = unit.meetings.create!(date: Date.new(2026, 12, 20), meeting_type: :sacrament_meeting)

      expect { delete meeting_path(empty) }.not_to change(::Meeting, :count)
      expect(flash[:alert]).to eq(I18n.t("controllers.application_controller.not_authorized"))
    end
  end

  context "with a program user" do
    before { login_as users(:sunny_program), scope: :user }

    it "can't change talks or create meetings" do
      expect { add_talk }.not_to change(::Talk, :count)
      expect { post meetings_path, params: { meeting: { date: "2026-12-13", meeting_type: "sacrament_meeting" } } }
        .not_to change(::Meeting, :count)
    end
  end
end
