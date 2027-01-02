require "rails_helper"

RSpec.describe "Talks" do
  before { login_as users(:sunny_bishopric), scope: :user }

  describe "GET /talks with a search" do
    let(:meeting) { units(:sunny_hills).meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }

    it "searches with a predicate that ignores case" do
      get talks_path

      expect(response.body).to include('name="q[speaker_name_or_purpose_or_topic_i_cont]"')
    end

    it "offers messages to an upcoming speaker, but not for a stake conference" do
      members(:bartell_randal).update!(email: "randal@example.com")
      upcoming = units(:sunny_hills).meetings.create!(date: 100.days.from_now.to_date, meeting_type: :sacrament_meeting)
      upcoming.talks.create!(speaker_name: "Bartell, Randal")

      get talks_path
      expect(response.body).to include("mailto:")

      upcoming.update!(meeting_type: :stake_conference)
      get talks_path
      expect(response.body).to include("Bartell, Randal")
      expect(response.body).not_to include("mailto:")
    end

    it "ignores case, in the speaker, purpose and topic" do
      meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude")
      meeting.talks.create!(speaker_name: "Lee, Ann", purpose: "Youth Speaker")
      meeting.talks.create!(speaker_name: "Jones, Sam", topic: "Faith")

      get talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "SMITH" })
      expect(response.body).to include("Smith, Jane")
      expect(response.body).not_to include("Jones, Sam")

      get talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "youth speaker" })
      expect(response.body).to include("Lee, Ann")

      get talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "gRATITUDE" })
      expect(response.body).to include("Smith, Jane")
      expect(response.body).not_to include("Lee, Ann")
    end
  end

  describe "GET /meetings/:meeting_id/talks/:id/edit, its Cancel link" do
    let(:meeting) { units(:sunny_hills).meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }
    let(:talk) { meeting.talks.create!(speaker_name: "Smith, Jane") }

    def cancel_href
      response.parsed_body.at_css("[data-escape-cancel-target=link]")["href"]
    end

    it "goes to the meeting's page from the page's frame, whatever page sent the request" do
      get edit_meeting_talk_path(meeting, talk),
          headers: { "Turbo-Frame" => "talk_frame", "Referer" => "http://www.example.com/meetings?limit=20" }

      expect(cancel_href).to eq(meeting_path(meeting))
    end

    it "goes to the meeting's page when the form is opened on its own" do
      get edit_meeting_talk_path(meeting, talk), headers: { "Referer" => "http://www.example.com/meetings" }

      expect(cancel_href).to eq(meeting_path(meeting))
    end
  end

  # Drag-to-reorder on the meeting's page (drag_controller) sends the talk's new place in its meeting.
  describe "PATCH /meetings/:meeting_id/talks/:id/move" do
    let(:meeting) { units(:sunny_hills).meetings.create!(date: Date.new(2027, 1, 3), meeting_type: :sacrament_meeting) }
    let(:second) { meeting.talks.create!(speaker_name: "Lee, Ann") }

    before do
      meeting.talks.create!(speaker_name: "Smith, Jane")
      second
    end

    def speakers = meeting.talks.order(:position).pluck(:speaker_name)

    it "moves the talk to the place given" do
      patch move_meeting_talk_path(meeting, second), params: { position: 1 }, as: :json

      expect(response).to have_http_status(:ok)
      expect(speakers).to eq(["Lee, Ann", "Smith, Jane"])
    end

    it "succeeds, changing nothing, when the talk is dropped back in its own place" do
      patch move_meeting_talk_path(meeting, second), params: { position: 2 }, as: :json

      expect(response).to have_http_status(:ok)
      expect(speakers).to eq(["Smith, Jane", "Lee, Ann"])
    end

    it "refuses a move with no place given" do
      patch move_meeting_talk_path(meeting, second), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq(["Position was not provided"])
    end
  end

  describe "PATCH /meetings/:meeting_id/talks/:id/reschedule" do
    let(:unit) { units(:sunny_hills) }
    let(:from) { unit.meetings.create!(date: Date.new(2027, 1, 3), meeting_type: :sacrament_meeting) }
    let(:to) { unit.meetings.create!(date: Date.new(2027, 1, 10), meeting_type: :sacrament_meeting) }
    let!(:first) { from.talks.create!(speaker_name: "Smith, Jane") }
    let(:params) { { new_meeting_id: to.id } }

    before do
      from.talks.create!(speaker_name: "Lee, Ann")
      to.talks.create!(speaker_name: "Jones, Sam")
    end

    def reschedule(talk = first, meeting: from, **extra)
      patch reschedule_meeting_talk_path(meeting, talk), params: params.merge(extra),
                                                         headers: { "HTTP_REFERER" => meeting_url(meeting) }
    end

    it "moves the talk to the end of the other meeting, closing the gap it leaves" do
      reschedule

      expect(to.talks.reload.map(&:speaker_name)).to eq(["Jones, Sam", "Smith, Jane"])
      expect(from.talks.reload.map { [it.speaker_name, it.position] }).to eq([["Lee, Ann", 1]])
    end

    it "goes back to the page it came from, with a message and what Undo needs" do
      reschedule

      expect(response).to redirect_to(meeting_url(from))
      expect(flash[:undo_move]).to eq("talk_id" => first.id, "meeting_id" => from.id, "position" => 1,
                                      "destination_id" => to.id,
                                      "message" => "Moved Smith, Jane's talk to January 10, 2027.")
      expect(flash[:notice]).to be_nil
    end

    it "puts the talk at new_position when one is given" do
      reschedule(new_position: "1")

      expect(to.talks.reload.map(&:speaker_name)).to eq(["Smith, Jane", "Jones, Sam"])
    end

    it "undoes a move, putting the talk back in its old meeting and position" do
      reschedule
      undo = flash[:undo_move]
      follow_redirect!

      patch reschedule_meeting_talk_path(undo["destination_id"], undo["talk_id"]),
            params: { new_meeting_id: undo["meeting_id"], new_position: undo["position"], undo: true },
            headers: { "HTTP_REFERER" => meeting_url(from) }

      expect(from.talks.reload.map(&:speaker_name)).to eq(["Smith, Jane", "Lee, Ann"])
      expect(to.talks.reload.map(&:speaker_name)).to eq(["Jones, Sam"])
      expect(flash[:notice]).to eq("Moved Smith, Jane's talk back to January 03, 2027.")
      expect(flash[:undo_move]).to be_nil
    end

    it "shows the move's message with an Undo button on the page it goes back to" do
      reschedule
      follow_redirect!

      undo = response.parsed_body.at_css("[role=status] form")
      expect(undo["action"]).to eq(reschedule_meeting_talk_path(to, first))
      expect(undo.at_css("input[name=new_meeting_id]")["value"]).to eq(from.id.to_s)
      expect(undo.at_css("input[name=new_position]")["value"]).to eq("1")
      expect(response.parsed_body.at_css("[role=status]").text).to include("Moved Smith, Jane's talk to January 10, 2027.")
      expect(response.parsed_body.css(".alert").text).not_to include("Moved Smith, Jane's talk")
    end

    it "moves a talk to a stake conference, since most meeting types are informational" do
      to.update!(meeting_type: :stake_conference)

      reschedule

      expect(first.reload.meeting).to eq(to)
    end

    it "logs the move as a web write" do
      allow(Rails.logger).to receive(:info).and_call_original

      reschedule

      expect(Rails.logger).to have_received(:info).with(/\[write\] via=web client=web .*talk_id=#{first.id}/)
    end

    context "when Talks::Move refuses the move" do
      it "refuses a speaker who already speaks in that meeting, and moves nothing" do
        to.talks.create!(speaker_name: "Smith, Jane")

        reschedule

        expect(response).to redirect_to(meeting_url(from))
        expect(flash[:alert]).to eq("Smith, Jane already has a talk on 2027-01-10, so it isn't moved there.")
        expect(flash[:undo_move]).to be_nil
        expect(first.reload.meeting).to eq(from)
      end

      it "refuses general conference, which takes no talks" do
        conference = unit.meetings.create!(date: Date.new(2027, 4, 4), meeting_type: :general_conference)

        reschedule(new_meeting_id: conference.id)

        expect(flash[:alert]).to eq("Ward members don't speak in general conference, so it can't have talks.")
        expect(first.reload.meeting).to eq(from)
      end

      it "refuses a position past the end of the meeting's talks" do
        reschedule(new_position: "5")

        expect(flash[:alert]).to start_with("new_position must be a whole number from 1 to 2")
        expect(first.reload.meeting).to eq(from)
      end

      it "refuses a position that isn't a whole number" do
        reschedule(new_position: "first")

        expect(flash[:alert]).to start_with("new_position must be a whole number")
      end
    end

    it "can't move a talk to another unit's meeting" do
      other = units(:pleasant_forest).meetings.create!(date: Date.new(2027, 1, 10), meeting_type: :sacrament_meeting)

      expect { reschedule(new_meeting_id: other.id) }.to raise_error(::ActiveRecord::RecordNotFound)
      expect(first.reload.meeting).to eq(from)
    end

    it "lets a clerk move a talk" do
      login_as users(:sunny_clerk), scope: :user

      reschedule

      expect(first.reload.meeting).to eq(to)
    end

    it "doesn't let someone who can't edit talks move one" do
      login_as users(:sunny_music), scope: :user

      reschedule

      expect(flash[:alert]).to eq(I18n.t("controllers.application_controller.not_authorized"))
      expect(first.reload.meeting).to eq(from)
    end
  end

  describe "GET /meetings/:meeting_id/talks/:id/destinations" do
    let(:unit) { units(:sunny_hills) }
    let(:from) { unit.meetings.create!(date: 10.days.from_now.to_date, meeting_type: :sacrament_meeting) }
    let!(:talk) { from.talks.create!(speaker_name: "Smith, Jane", purpose: "Youth Speaker", topic: "Faith") }
    let(:sheet) { response.parsed_body.at_css("turbo-frame#move_sheet") }

    def options
      sheet.css("form").map { |form| form.at_css("button").text.squish }
    end

    before do
      unit.meetings.where(date: Date.current..).where.not(id: from.id).destroy_all
      unit.meetings.create!(date: 3.days.ago.to_date, meeting_type: :sacrament_meeting)
      full = unit.meetings.create!(date: from.date + 7, meeting_type: :sacrament_meeting)
      2.times { |i| full.talks.create!(speaker_name: "Example, Speaker #{i}") }
      unit.meetings.create!(date: from.date + 14, meeting_type: :sacrament_meeting)
      unit.meetings.create!(date: from.date + 21, meeting_type: :stake_conference)
      unit.meetings.create!(date: from.date + 28, meeting_type: :general_conference)
    end

    it "lists meetings from today on but the talk's own and general conference, soonest first, with how its speakers stand" do
      get destinations_meeting_talk_path(from, talk)

      expect(sheet.text).to include("Smith, Jane · Youth Speaker · \"Faith\"")
      expect(options).to eq([
                              "#{ApplicationController.helpers.short_meeting_date(from.date + 7)} Sacrament meeting 2 of 2 speakers",
                              "#{ApplicationController.helpers.short_meeting_date(from.date + 14)} Sacrament meeting Needs 2 speakers",
                              "#{ApplicationController.helpers.short_meeting_date(from.date + 21)} Stake conference No talks",
                            ])
    end

    it "moves the talk to the meeting chosen, leaving the sheet's frame for the whole page" do
      get destinations_meeting_talk_path(from, talk)

      form = sheet.at_css("form")
      expect(form["action"]).to eq(reschedule_meeting_talk_path(from, talk))
      expect(form["data-turbo-frame"]).to eq("_top")
      expect(form.at_css("input[name=new_meeting_id]")["value"]).to eq(unit.meetings.find_by(date: from.date + 7).id.to_s)
    end

    it "isn't offered to someone who can't move talks" do
      login_as users(:sunny_music), scope: :user

      get destinations_meeting_talk_path(from, talk)

      expect(flash[:alert]).to eq(I18n.t("controllers.application_controller.not_authorized"))
    end
  end
end
