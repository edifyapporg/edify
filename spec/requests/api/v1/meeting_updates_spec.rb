require "rails_helper"

RSpec.describe "API v1 meeting updates" do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read_write") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:json) { response.parsed_body }
  let!(:meeting) do
    unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting, scheduler: user,
                          presider_name: "Bishop Young", conductor_name: "Brother Ruiz")
  end

  def make_request(date: "2026-12-06", **params)
    patch "/api/v1/meetings/#{date}", params: params.to_json,
                                      headers: headers.merge("Content-Type" => "application/json")
  end

  def contributors(**names)
    { "presider" => nil, "conductor" => nil, "chorister" => nil, "organist" => nil, "opening_prayer" => nil,
      "closing_prayer" => nil }.merge(names.transform_keys(&:to_s))
  end

  describe "PATCH /api/v1/meetings/:date" do
    it "previews by default, showing the meeting before and after, and saves nothing" do
      make_request(meeting_type: "testimony_meeting", organist: "Sister Park")

      expect(response).to have_http_status(:ok)
      expect(json["dry_run"]).to be(true)
      before_contributors = contributors(presider: "Bishop Young", conductor: "Brother Ruiz")
      expect(json["changes"].sole).to eq(
        "action" => "update", "record" => "meeting",
        "before" => { "date" => "2026-12-06", "meeting_type" => "sacrament_meeting", "scheduler" => user.name,
                      "contributors" => before_contributors },
        "after" => { "date" => "2026-12-06", "meeting_type" => "testimony_meeting", "scheduler" => user.name,
                     "contributors" => before_contributors.merge("organist" => "Sister Park") }
      )
      expect(json["meeting"]).to include("meeting_type" => "testimony_meeting")
      expect(meeting.reload).to have_attributes(meeting_type: "sacrament_meeting", organist_name: nil)
    end

    it "refuses to make a meeting with talks a general conference, in a preview too" do
      meeting.talks.create!(speaker_name: "Lee, Ann")

      [true, false].each do |dry_run|
        make_request(meeting_type: "general_conference", dry_run: dry_run)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig("error", "message")).to include("Move or delete the talks before changing the type.")
      end
      expect(meeting.reload).to be_sacrament_meeting
    end

    it "saves only the fields given when dry_run is false, and logs it" do
      allow(::Rails.logger).to receive(:info).and_call_original

      make_request(conductor: "  Brother   Diaz ", presider: nil, closing_prayer: "", dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(meeting.reload).to have_attributes(conductor_name: "Brother Diaz", presider_name: nil,
                                                meeting_type: "sacrament_meeting", scheduler: user)
      expect(::Rails.logger).to have_received(:info)
        .with("[write] via=api client=api_token:#{api_token.id} user_id=#{user.id} action=update " \
              "meeting_id=#{meeting.id}")
    end

    it "changes nothing, successfully, when nothing differs" do
      make_request(presider: "Bishop Young", dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(json["changes"]).to eq([])
    end

    describe "the scheduler" do
      let!(:other_bishopric) do
        units(:sunny_hills).users.create!(first_name: "Second", last_name: "Counselor",
                                          email: "second@example.com", password: "password123",
                                          role: :bishopric)
      end

      it "names a bishopric member" do
        make_request(scheduler: "second counselor", dry_run: false)
        expect(meeting.reload.scheduler).to eq(other_bishopric)
      end

      it "is no one for unassigned" do
        make_request(scheduler: "unassigned", dry_run: false)
        expect(meeting.reload.scheduler).to be_nil
      end

      it "refuses someone outside the bishopric, listing who can be named" do
        make_request(scheduler: "Nobody Here")

        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig("error", "message")).to start_with("No bishopric member is named Nobody Here. Use ")
      end
    end

    [
      [{ meeting_type: "picnic" }, "meeting_type must be one of"],
      [{ organist: 7 }, "organist must be a name, or null to clear it."],
      [{ dry_run: "maybe" }, "dry_run must be true or false."],
    ].each do |params, message|
      it "refuses #{params}, saving nothing" do
        make_request(**params, dry_run: params.fetch(:dry_run, false))

        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]).to include("code" => "invalid_request", "message" => a_string_including(message))
        expect(meeting.reload).to have_attributes(meeting_type: "sacrament_meeting", organist_name: nil)
      end
    end

    it "is not found for a date with no meeting" do
      make_request(date: "2026-12-13", organist: "Sister Park")

      expect(response).to have_http_status(:not_found)
      expect(json.dig("error", "code")).to eq("not_found")
    end

    it "refuses a date not written as YYYY-MM-DD" do
      make_request(date: "12-06-2026", organist: "Sister Park")
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "changes only the token's unit's meeting, ignoring a unit id" do
      other = units(:pleasant_forest).meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting)

      make_request(organist: "Sister Park", unit_id: other.unit_id, dry_run: false)

      expect(meeting.reload.organist_name).to eq("Sister Park")
      expect(other.reload.organist_name).to be_nil
    end

    context "with a read-only token" do
      let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read") }

      it "is forbidden, saving nothing" do
        make_request(organist: "Sister Park", dry_run: false)

        expect(response).to have_http_status(:forbidden)
        expect(meeting.reload.organist_name).to be_nil
      end
    end

    context "with a music leader" do
      let(:user) { users(:sunny_music) }

      it "may change the meeting type, as in the web app" do
        make_request(meeting_type: "testimony_meeting", dry_run: false)
        expect(meeting.reload.meeting_type).to eq("testimony_meeting")
      end

      it "can't change the scheduler, so changes nothing in that request" do
        make_request(scheduler: "unassigned", organist: "Sister Park", dry_run: false)

        expect(response).to have_http_status(:forbidden)
        expect(meeting.reload).to have_attributes(scheduler: user, organist_name: nil)
      end
    end

    context "with a clerk" do
      let(:user) { users(:sunny_clerk) }

      it "may change the scheduler" do
        make_request(scheduler: "unassigned", dry_run: false)
        expect(meeting.reload.scheduler).to be_nil
      end
    end
  end
end
