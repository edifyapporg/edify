require "rails_helper"

RSpec.describe "API v1 talk moves" do
  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read_write") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:json) { response.parsed_body }
  let!(:meeting) do
    units(:sunny_hills).meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting).tap do |m|
      %w[Alpha Bravo Charlie].each { m.talks.create!(speaker_name: "#{it}, Speaker", topic: it) }
    end
  end

  def make_request(position: 3, speaker: "Charlie, Speaker", new_position: 1, date: "2026-12-06", **params)
    post "/api/v1/meetings/#{date}/talks/#{position}/move",
         params: { speaker: speaker, new_position: new_position, **params }.to_json,
         headers: headers.merge("Content-Type" => "application/json")
  end

  def speakers
    meeting.talks.reload.map(&:speaker_name)
  end

  describe "POST /api/v1/meetings/:date/talks/:position/move" do
    it "previews by default, showing the new order, and saves nothing" do
      make_request

      expect(response).to have_http_status(:ok)
      expect(json["dry_run"]).to be(true)
      expect(json["changes"].sole).to eq(
        "action" => "update", "record" => "talk",
        "before" => { "date" => "2026-12-06", "position" => 3, "speaker" => "Charlie, Speaker", "purpose" => nil,
                      "topic" => "Charlie" },
        "after" => { "date" => "2026-12-06", "position" => 1, "speaker" => "Charlie, Speaker", "purpose" => nil,
                     "topic" => "Charlie" }
      )
      expect(json["meeting"]["talks"].map { it.values_at("position", "speaker") })
        .to eq([[1, "Charlie, Speaker"], [2, "Alpha, Speaker"], [3, "Bravo, Speaker"]])
      expect(speakers).to eq(["Alpha, Speaker", "Bravo, Speaker", "Charlie, Speaker"])
    end

    it "refuses a move to general conference, in a preview too" do
      units(:sunny_hills).meetings.create!(date: Date.new(2027, 4, 4), meeting_type: :general_conference)

      [true, false].each do |dry_run|
        make_request(new_date: "2027-04-04", dry_run: dry_run)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig("error", "message")).to start_with("Ward members don't speak in general conference")
      end
      expect(speakers).to include("Charlie, Speaker")
    end

    it "moves the talk when dry_run is false, shifting the others, and logs it" do
      allow(::Rails.logger).to receive(:info).and_call_original

      make_request(position: 1, speaker: "alpha,  speaker", new_position: 3, dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(speakers).to eq(["Bravo, Speaker", "Charlie, Speaker", "Alpha, Speaker"])
      expect(json["meeting"]["talks"].pluck("speaker")).to eq(speakers)
      expect(::Rails.logger).to have_received(:info).with(a_string_including("action=update talk_id="))
    end

    it "changes nothing when the talk is already there" do
      make_request(position: 2, speaker: "Bravo, Speaker", new_position: 2, dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(json["changes"]).to eq([])
    end

    it "refuses a stale view, naming the talk there now" do
      make_request(speaker: "Alpha, Speaker", dry_run: false)

      expect(response).to have_http_status(:conflict)
      expect(json.dig("error", "talk", "speaker")).to eq("Charlie, Speaker")
      expect(speakers.first).to eq("Alpha, Speaker")
    end

    it "needs new_position when the talk stays in its meeting" do
      post "/api/v1/meetings/2026-12-06/talks/3/move", params: { speaker: "Charlie, Speaker" }.to_json,
                                                       headers: headers.merge("Content-Type" => "application/json")

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "message")).to eq("Give new_position, new_date or both.")
    end

    describe "to another meeting" do
      let!(:other) do
        units(:sunny_hills).meetings.create!(date: Date.new(2026, 12, 13), meeting_type: :sacrament_meeting).tap do |m|
          %w[Delta Echo].each { m.talks.create!(speaker_name: "#{it}, Speaker") }
        end
      end

      def other_speakers
        other.talks.reload.map(&:speaker_name)
      end

      it "previews the talk in the new meeting, with its dates, and saves nothing" do
        make_request(position: 2, speaker: "Bravo, Speaker", new_date: "2026-12-13", new_position: 1)

        expect(response).to have_http_status(:ok)
        expect(json["changes"].sole.slice("before", "after").transform_values { it.slice("date", "position") })
          .to eq("before" => { "date" => "2026-12-06", "position" => 2 },
                 "after" => { "date" => "2026-12-13", "position" => 1 })
        expect(json["meeting"]["date"]).to eq("2026-12-13")
        expect(json["meeting"]["talks"].map { it.values_at("position", "speaker") })
          .to eq([[1, "Bravo, Speaker"], [2, "Delta, Speaker"], [3, "Echo, Speaker"]])
        expect(speakers).to eq(["Alpha, Speaker", "Bravo, Speaker", "Charlie, Speaker"])
        expect(other_speakers).to eq(["Delta, Speaker", "Echo, Speaker"])
      end

      it "moves the talk with its topic when dry_run is false, closing the gap it leaves" do
        make_request(position: 2, speaker: "Bravo, Speaker", new_date: "2026-12-13", new_position: 2, dry_run: false)

        expect(response).to have_http_status(:ok)
        expect(speakers).to eq(["Alpha, Speaker", "Charlie, Speaker"])
        expect(meeting.talks.reload.map(&:position)).to eq([1, 2])
        expect(other_speakers).to eq(["Delta, Speaker", "Bravo, Speaker", "Echo, Speaker"])
        expect(other.talks.find_by(speaker_name: "Bravo, Speaker").topic).to eq("Bravo")
      end

      it "puts the talk last without new_position" do
        post "/api/v1/meetings/2026-12-06/talks/1/move",
             params: { speaker: "Alpha, Speaker", new_date: "2026-12-13", dry_run: false }.to_json,
             headers: headers.merge("Content-Type" => "application/json")

        expect(other_speakers).to eq(["Delta, Speaker", "Echo, Speaker", "Alpha, Speaker"])
      end

      it "allows one past the last talk there, but no further" do
        make_request(new_date: "2026-12-13", new_position: 4)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig("error", "message"))
          .to eq("new_position must be a whole number from 1 to 3, one past the talks on 2026-12-13.")
      end

      it "refuses a speaker who already has a talk there" do
        other.talks.create!(speaker_name: "charlie,  speaker")

        make_request(new_date: "2026-12-13", dry_run: false)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig("error", "message")).to eq("Charlie, Speaker already has a talk on 2026-12-13, so it isn't " \
                                                   "moved there.")
        expect(speakers.last).to eq("Charlie, Speaker")
      end

      it "is not found for a date with no meeting, moving nothing" do
        make_request(new_date: "2026-12-20", dry_run: false)

        expect(response).to have_http_status(:not_found)
        expect(json.dig("error", "message")).to start_with("The ward has no meeting on 2026-12-20.")
        expect(speakers.last).to eq("Charlie, Speaker")
      end

      it "finds only the unit's own meeting on new_date" do
        units(:pleasant_forest).meetings.create!(date: Date.new(2026, 12, 20), meeting_type: :sacrament_meeting)
        make_request(new_date: "2026-12-20", dry_run: false)
        expect(response).to have_http_status(:not_found)
      end

      it "refuses a new_date not written as YYYY-MM-DD" do
        make_request(new_date: "12/13/2026")
        expect(json.dig("error", "message")).to start_with("new_date must be a date")
      end

      it "treats its own date as a move within the meeting" do
        make_request(new_date: "2026-12-06", new_position: 1, dry_run: false)
        expect(speakers.first).to eq("Charlie, Speaker")
      end
    end

    [0, 4, "first", nil].each do |new_position|
      it "refuses a new_position of #{new_position.inspect}" do
        make_request(new_position: new_position, dry_run: false)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig("error", "message")).to start_with("new_position must be a whole number from 1")
        expect(speakers.first).to eq("Alpha, Speaker")
      end
    end

    it "is not found for a position with no talk" do
      make_request(position: 4)
      expect(response).to have_http_status(:not_found)
    end

    it "is not found for a date with no meeting" do
      make_request(date: "2026-12-13")
      expect(response).to have_http_status(:not_found)
    end

    context "with a read-only token" do
      let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read") }

      it "is forbidden" do
        make_request(dry_run: false)
        expect(response).to have_http_status(:forbidden)
      end
    end

    context "with a music leader, who can't move talks in the web app either" do
      let(:user) { users(:sunny_music) }

      it "is forbidden" do
        make_request(dry_run: false)

        expect(response).to have_http_status(:forbidden)
        expect(speakers.first).to eq("Alpha, Speaker")
      end
    end
  end
end
