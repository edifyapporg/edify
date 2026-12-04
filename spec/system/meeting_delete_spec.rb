require "rails_helper"

RSpec.describe "Deleting a meeting", :js do
  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meetings_path
  end

  def delete_meeting(meeting)
    accept_confirm("Delete this meeting?") { find("##{ActionView::RecordIdentifier.dom_id(meeting)} .card-header .btn-outline-danger").click }
  end

  context "when the meeting has no talks" do
    let(:meeting) { meetings(:meeting_1) }

    it "deletes the meeting and its songs and removes it from the list" do
      song_ids = meeting.songs.ids
      delete_meeting(meeting)

      expect(page).to have_no_css("##{ActionView::RecordIdentifier.dom_id(meeting)}")
      expect(Meeting.exists?(meeting.id)).to be(false)
      expect(Song.where(id: song_ids)).to be_empty
    end
  end

  # A talk takes its date and ward from its meeting, so deleting the meeting would lose the speaker's history.
  context "when the meeting has talks" do
    let(:meeting) { meetings(:meeting_2) }

    let(:card) { "##{ActionView::RecordIdentifier.dom_id(meeting)}" }
    let(:alert) { "##{ActionView::RecordIdentifier.dom_id(meeting, :destroy_refused)}" }

    it "keeps the meeting and its talks and says why just above the meeting" do
      talk_ids = meeting.talks.ids
      delete_meeting(meeting)

      expect(page).to have_css("#{alert} + #{card}")
      expect(page).to have_css(alert, text: "This meeting has talks. Delete them before deleting the meeting.")
      expect(meeting.talks.reload.ids).to match_array(talk_ids)
    end

    it "shows the reason once when asked again" do
      delete_meeting(meeting)
      find(alert).execute_script("this.classList.add('first-refusal')")
      delete_meeting(meeting)

      # Wait for the second refusal to arrive before counting.
      expect(page).to have_css("#{alert}:not(.first-refusal)")
      expect(page).to have_css(alert, count: 1)
    end
  end
end
