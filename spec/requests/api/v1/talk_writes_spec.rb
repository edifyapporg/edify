require "rails_helper"

RSpec.describe "API v1 talk writes" do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read_write") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}", "Content-Type" => "application/json" } }
  let(:json) { response.parsed_body }
  let(:meeting) { unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting) }

  before do
    meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude")
    meeting.talks.create!(speaker_name: "Jones, Sam", purpose: "Youth Speaker")
    meeting.talks.create!(speaker_name: "Lee, Ann", topic: "Faith")
  end

  def program
    meeting.talks.reload.map { [it.position, it.speaker_name] }
  end

  def talks_in(body)
    body.dig("meeting", "talks").map { [it["position"], it["speaker"]] }
  end

  def add(date: "2026-12-06", **params)
    post api_v1_meeting_talks_path(date), params: params.to_json, headers: headers
  end

  def update(position, date: "2026-12-06", **params)
    patch api_v1_meeting_talk_path(date, position), params: params.to_json, headers: headers
  end

  def remove(position, date: "2026-12-06", **params)
    delete api_v1_meeting_talk_path(date, position), params: params.to_json, headers: headers
  end

  describe "POST /api/v1/meetings/:date/talks" do
    it "refuses a talk on a general conference, in a preview too" do
      unit.meetings.create!(date: Date.new(2027, 4, 4), meeting_type: :general_conference)

      [true, false].each do |dry_run|
        expect { add(date: "2027-04-04", speaker: "Bartell, Randal", dry_run: dry_run) }.not_to change(::Talk, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig("error", "message")).to start_with("Ward members don't speak in general conference")
      end
    end

    it "previews the talk at the end of the program, changing nothing" do
      expect { add(speaker: "Bartell, Randal", topic: "Hope") }.not_to change(::Talk, :count)

      expect(response).to have_http_status(:ok)
      expect(json["changes"]).to eq([{ "action" => "create", "record" => "talk", "before" => nil,
                                       "after" => { "position" => 4, "speaker" => "Bartell, Randal", "purpose" => nil,
                                                    "topic" => "Hope" },
                                       "member_match" => "one" }])
      expect(talks_in(json).last).to eq([4, "Bartell, Randal"])
    end

    it "adds the talk when dry_run is false, linking the member as the web form does, and logs it" do
      allow(::Rails.logger).to receive(:info).and_call_original

      add(speaker: " Bartell,  Randal ", purpose: "New Ward Member", dry_run: false)

      expect(response).to have_http_status(:created)
      talk = meeting.talks.reload.last
      expect(talk).to have_attributes(position: 4, speaker_name: "Bartell, Randal", purpose: "New Ward Member",
                                      member: members(:bartell_randal))
      expect(::Rails.logger).to have_received(:info).with(/\A\[write\] via=api .* action=create talk_id=#{talk.id}\z/)
    end

    it "reports a speaker who matches no member, or several" do
      add(speaker: "Visitor, A")
      expect(json.dig("changes", 0, "member_match")).to eq("none")

      unit.members.create!(name: "Bartell, Randal", gender: :male, birthdate: "1990-01-01",
                           synced_on: unit.last_synced_on)
      add(speaker: "Bartell, Randal")
      expect(response.parsed_body.dig("changes", 0, "member_match")).to eq("several")
    end

    it "changes nothing for a speaker already on the meeting, so a repeat is harmless" do
      expect { add(speaker: "jones, sam", dry_run: false) }.not_to change(::Talk, :count)
      expect(response).to have_http_status(:ok)
      expect(json["changes"]).to eq([])
    end

    it "refuses a missing speaker" do
      add(topic: "Hope", dry_run: false)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]["message"]).to eq("speaker must be the speaker's name.")
    end

    it "is not found when the date has no meeting, pointing to meeting creation" do
      expect { add(date: "2026-12-13", speaker: "Lee, Ann", dry_run: false) }.not_to change(::Meeting, :count)

      expect(response).to have_http_status(:not_found)
      expect(json["error"]).to eq("code" => "not_found", "message" => "The ward has no meeting on 2026-12-13. " \
                                                                      "Create the meeting first, with its meeting type.")
    end
  end

  describe "PATCH /api/v1/meetings/:date/talks/:position" do
    it "previews the change, showing the talk before and after, changing nothing" do
      update(2, speaker: "Jones, Sam", topic: "Service", purpose: nil)

      expect(json["changes"]).to eq([{ "action" => "update", "record" => "talk",
                                       "before" => { "position" => 2, "speaker" => "Jones, Sam",
                                                     "purpose" => "Youth Speaker", "topic" => nil },
                                       "after" => { "position" => 2, "speaker" => "Jones, Sam", "purpose" => nil,
                                                    "topic" => "Service" } }])
      expect(meeting.talks.find_by!(position: 2)).to have_attributes(topic: nil, purpose: "Youth Speaker")
    end

    it "replaces the speaker when dry_run is false, leaving fields not given alone" do
      update(1, speaker: "smith, jane", new_speaker: "Bartell, Randal", dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(json.dig("changes", 0, "member_match")).to eq("one")
      expect(meeting.talks.find_by!(position: 1)).to have_attributes(speaker_name: "Bartell, Randal",
                                                                     topic: "Gratitude",
                                                                     member: members(:bartell_randal))
    end

    it "changes nothing when the values are already set, so a repeat is harmless" do
      update(1, speaker: "Smith, Jane", topic: "Gratitude", dry_run: false)
      expect(json["changes"]).to eq([])
    end

    it "refuses a stale view with 409, naming the talk now in that position" do
      update(2, speaker: "Smith, Jane", topic: "Service", dry_run: false)

      expect(response).to have_http_status(:conflict)
      expect(json["error"]).to eq(
        "code" => "conflict",
        "message" => "Position 2 is Jones, Sam's talk, not Smith, Jane's. Get the meeting again to see its talks as " \
                     "they are now.",
        "talk" => { "position" => 2, "speaker" => "Jones, Sam", "purpose" => "Youth Speaker", "topic" => nil }
      )
      expect(meeting.talks.find_by!(position: 2).topic).to be_nil
    end

    it "refuses a request without the current speaker" do
      update(2, topic: "Service")
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "is not found for a position with no talk" do
      update(4, speaker: "Lee, Ann")
      expect(response).to have_http_status(:not_found)
      expect(json["error"]["message"]).to eq("The meeting on 2026-12-06 has no talk in position 4; it has 3 talks.")
    end

    %w[0 two].each do |position|
      it "refuses the position #{position}" do
        update(position, speaker: "Lee, Ann")
        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]["message"]).to eq("position must be a whole number from 1.")
      end
    end
  end

  describe "DELETE /api/v1/meetings/:date/talks/:position" do
    it "previews the removal and the new order, changing nothing" do
      remove(1, speaker: "Smith, Jane")

      expect(json["changes"]).to eq([{ "action" => "destroy", "record" => "talk",
                                       "before" => { "position" => 1, "speaker" => "Smith, Jane", "purpose" => nil,
                                                     "topic" => "Gratitude" },
                                       "after" => nil }])
      expect(talks_in(json)).to eq([[1, "Jones, Sam"], [2, "Lee, Ann"]])
      expect(program).to eq([[1, "Smith, Jane"], [2, "Jones, Sam"], [3, "Lee, Ann"]])
    end

    it "removes the talk when dry_run is false and moves the later talks up" do
      remove(1, speaker: "Smith, Jane", dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(talks_in(json)).to eq([[1, "Jones, Sam"], [2, "Lee, Ann"]])
      expect(program).to eq([[1, "Jones, Sam"], [2, "Lee, Ann"]])
    end

    it "never removes a second talk when repeated" do
      remove(1, speaker: "Smith, Jane", dry_run: false)
      remove(1, speaker: "Smith, Jane", dry_run: false)
      expect(response).to have_http_status(:conflict)

      remove(3, speaker: "Lee, Ann", dry_run: false)
      expect(response).to have_http_status(:not_found)
      expect(program).to eq([[1, "Jones, Sam"], [2, "Lee, Ann"]])
    end
  end

  context "with a read-only token" do
    let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

    it "is forbidden, changing nothing" do
      remove(1, speaker: "Smith, Jane", dry_run: false)
      expect(response).to have_http_status(:forbidden)
      expect(json["error"]["code"]).to eq("insufficient_scope")
      expect(program.size).to eq(3)
    end
  end

  context "with a clerk" do
    let(:user) { users(:sunny_clerk) }

    it "adds, changes and removes talks like the bishopric" do
      add(speaker: "Bartell, Randal", dry_run: false)
      expect(response).to have_http_status(:created)
      update(1, speaker: "Smith, Jane", topic: "Hope", dry_run: false)
      expect(response).to have_http_status(:ok)
      remove(2, speaker: "Jones, Sam", dry_run: false)
      expect(response).to have_http_status(:ok)

      expect(program).to eq([[1, "Smith, Jane"], [2, "Lee, Ann"], [3, "Bartell, Randal"]])
      expect(meeting.talks.find_by(speaker_name: "Smith, Jane").topic).to eq("Hope")
    end
  end

  %i[sunny_music sunny_program].each do |role_user|
    context "with #{role_user}, whose role can't change talks" do
      let(:user) { users(role_user) }
      # Music leaders can hold write tokens; a program user's token here was made while the role could write.
      let(:api_token) { ::ApiToken.create!(user: user, name: "Writer").tap { it.update!(scopes: %w[read write]) } }

      it "is forbidden, changing nothing" do
        add(speaker: "Bartell, Randal", dry_run: false)
        update(1, speaker: "Smith, Jane", topic: "Hope", dry_run: false)
        remove(1, speaker: "Smith, Jane", dry_run: false)

        expect(response).to have_http_status(:forbidden)
        expect(json["error"]["code"]).to eq("forbidden")
        expect(program).to eq([[1, "Smith, Jane"], [2, "Jones, Sam"], [3, "Lee, Ann"]])
      end
    end
  end

  context "with a leader from another unit" do
    let(:user) { users(:pleasant_one) }

    it "can't reach this unit's meeting" do
      remove(1, speaker: "Smith, Jane", dry_run: false)
      expect(response).to have_http_status(:not_found)
      expect(program.size).to eq(3)
    end
  end
end
