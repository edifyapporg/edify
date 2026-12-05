require "rails_helper"

RSpec.describe "API v1 meeting deletion" do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read_write") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}", "Content-Type" => "application/json" } }
  let(:json) { response.parsed_body }
  let!(:meeting) do
    unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :testimony_meeting, scheduler: user).tap do |m|
      m.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")
      m.songs.create!(song_type: :prelude, title: "Prelude in C")
    end
  end

  def delete_meeting(date: "2026-12-06", **params)
    delete "/api/v1/meetings/#{date}", params: params.to_json, headers: headers
  end

  def meeting_exists?
    ::Meeting.exists?(meeting.id)
  end

  describe "DELETE /api/v1/meetings/:date" do
    it "previews the meeting and each of its songs, deleting nothing" do
      expect { delete_meeting }.not_to change(::Song, :count)

      expect(response).to have_http_status(:ok)
      expect(json).to eq(
        "dry_run" => true,
        "changes" => [
          { "action" => "destroy", "record" => "meeting", "after" => nil,
            "before" => { "date" => "2026-12-06", "meeting_type" => "testimony_meeting", "scheduler" => user.name } },
          { "action" => "destroy", "record" => "song", "after" => nil,
            "before" => { "song_type" => "prelude", "title" => "Prelude in C" } },
          { "action" => "destroy", "record" => "song", "after" => nil,
            "before" => { "song_type" => "opening_hymn", "title" => "The Spirit of God #2" } },
        ],
        "meeting" => nil
      )
      expect(meeting_exists?).to be(true)
    end

    it "deletes the meeting and its songs when dry_run is false, and logs each" do
      allow(::Rails.logger).to receive(:info).and_call_original
      song_ids = meeting.songs.ids

      delete_meeting(dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(json).to include("dry_run" => false, "meeting" => nil)
      expect(meeting_exists?).to be(false)
      expect(::Song.where(id: song_ids)).to be_empty
      expect(::Rails.logger).to have_received(:info).with(
        "[write] via=api client=api_token:#{api_token.id} user_id=#{user.id} action=destroy meeting_id=#{meeting.id}"
      )
      expect(::Rails.logger).to have_received(:info).with(/\A\[write\] via=api .* action=destroy song_id=\d+\z/).twice
    end

    it "is not found on a repeat, deleting nothing else" do
      delete_meeting(dry_run: false)
      expect { delete_meeting(dry_run: false) }.not_to change(::Meeting, :count)

      expect(response).to have_http_status(:not_found)
      expect(json["error"]).to eq("code" => "not_found", "message" => "The ward has no meeting on 2026-12-06.")
    end

    it "refuses a meeting with talks, saying to remove them first, in a preview too" do
      meeting.talks.create!(speaker_name: "Smith, Jane")

      [true, false].each do |dry_run|
        delete_meeting(dry_run: dry_run)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]["message"]).to eq(
          "The meeting on 2026-12-06 has 1 talk, so it can't be deleted. Remove its talks first, then delete the meeting."
        )
      end
      expect(meeting_exists?).to be(true)
      expect(meeting.songs.count).to eq(2)
    end

    it "refuses a date that isn't real" do
      delete_meeting(date: "2026-02-30", dry_run: false)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]["message"]).to eq("date must be a date written as YYYY-MM-DD.")
    end

    it "refuses a dry_run that isn't a boolean, deleting nothing" do
      delete_meeting(dry_run: "no")
      expect(response).to have_http_status(:unprocessable_content)
      expect(meeting_exists?).to be(true)
    end

    it "ignores a unit id supplied in the request" do
      other = units(:pleasant_forest).meetings.create!(date: Date.new(2026, 12, 13), meeting_type: :sacrament_meeting)

      delete_meeting(date: "2026-12-13", unit_id: other.unit_id, dry_run: false)

      expect(response).to have_http_status(:not_found)
      expect(::Meeting.exists?(other.id)).to be(true)
    end

    context "with a clerk" do
      let(:user) { users(:sunny_clerk) }

      it "deletes the meeting" do
        delete_meeting(dry_run: false)
        expect(response).to have_http_status(:ok)
        expect(meeting_exists?).to be(false)
      end
    end

    %i[sunny_music sunny_program].each do |role_user|
      context "with #{role_user}" do
        let(:user) { users(role_user) }
        let(:api_token) { ::ApiToken.create!(user: user, name: "Old token").tap { it.update!(scopes: %w[read write]) } }

        it "is forbidden, deleting nothing" do
          delete_meeting(dry_run: false)
          expect(response).to have_http_status(:forbidden)
          expect(json["error"]["code"]).to eq("forbidden")
          expect(meeting_exists?).to be(true)
        end
      end
    end

    context "with a read-only token" do
      let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

      it "is forbidden, deleting nothing" do
        delete_meeting(dry_run: false)
        expect(json["error"]["code"]).to eq("insufficient_scope")
        expect(meeting_exists?).to be(true)
      end
    end

    context "without a token" do
      let(:headers) { { "Content-Type" => "application/json" } }

      it "is unauthorized" do
        delete_meeting(dry_run: false)
        expect(response).to have_http_status(:unauthorized)
        expect(meeting_exists?).to be(true)
      end
    end
  end
end
