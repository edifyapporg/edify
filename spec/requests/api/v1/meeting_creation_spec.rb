require "rails_helper"

RSpec.describe "API v1 meeting creation" do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read_write") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:json) { response.parsed_body }
  let(:date) { Date.new(2026, 12, 6) }

  def make_request(**params)
    post api_v1_meetings_path, params: { date: date.iso8601, meeting_type: "testimony_meeting" }.merge(params).to_json,
                               headers: headers.merge("Content-Type" => "application/json")
  end

  def created_meeting
    unit.meetings.find_by(date: date)
  end

  describe "POST /api/v1/meetings" do
    it "previews by default, creating nothing" do
      expect { make_request }.not_to change(::Meeting, :count)

      expect(response).to have_http_status(:ok)
      expect(json).to eq(
        "dry_run" => true,
        "changes" => [{ "action" => "create", "record" => "meeting", "before" => nil,
                        "after" => { "date" => "2026-12-06", "meeting_type" => "testimony_meeting",
                                     "scheduler" => user.name } }],
        "meeting" => { "date" => "2026-12-06", "meeting_type" => "testimony_meeting", "scheduler" => user.name,
                       "contributors" => { "presider" => nil, "conductor" => nil, "chorister" => nil,
                                           "organist" => nil, "opening_prayer" => nil, "closing_prayer" => nil },
                       "talks" => [], "songs" => [] }
      )
    end

    it "creates exactly that meeting when dry_run is false, and logs it" do
      allow(::Rails.logger).to receive(:info).and_call_original

      expect { make_request(dry_run: false) }.to change(::Meeting, :count).by(1)

      expect(response).to have_http_status(:created)
      expect(json["dry_run"]).to be(false)
      expect(created_meeting).to have_attributes(meeting_type: "testimony_meeting", scheduler: user)
      expect(::Rails.logger).to have_received(:info).with(
        "[write] via=api client=api_token:#{api_token.id} user_id=#{user.id} action=create " \
        "meeting_id=#{created_meeting.id}"
      )
    end

    it "refuses a dry_run that isn't a boolean, creating nothing" do
      expect { make_request(dry_run: "no") }.not_to change(::Meeting, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    [nil, "fast_sunday", ["testimony_meeting"]].each do |meeting_type|
      it "refuses the meeting type #{meeting_type.inspect} rather than guessing" do
        make_request(meeting_type: meeting_type, dry_run: false)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]["message"]).to start_with("meeting_type must be one of sacrament_meeting, ")
        expect(created_meeting).to be_nil
      end
    end

    ["2026-02-30", "12/6/2026", nil].each do |bad_date|
      it "refuses the date #{bad_date.inspect}" do
        make_request(date: bad_date)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]["message"]).to eq("date must be a date written as YYYY-MM-DD.")
      end
    end

    it "refuses a date that already has a meeting, rather than changing it" do
      unit.meetings.create!(date: date, meeting_type: :sacrament_meeting)

      expect { make_request(dry_run: false) }.not_to change(::Meeting, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]["message"]).to eq(
        "The ward already has a meeting on 2026-12-06 (sacrament_meeting), and a ward has only one meeting a day."
      )
      expect(created_meeting.meeting_type).to eq("sacrament_meeting")
    end

    it "creates the meeting in the token's unit, ignoring a unit id" do
      make_request(dry_run: false, unit_id: units(:pleasant_forest).id)
      expect(created_meeting).to be_present
      expect(units(:pleasant_forest).meetings.find_by(date: date)).to be_nil
    end

    describe "the scheduler" do
      let!(:counselor) do
        unit.users.create!(first_name: "Second", last_name: "Counselor", email: "counselor@example.com",
                           password: "password123", role: :bishopric, confirmed_at: Time.current)
      end

      it "names a bishopric member, ignoring case and surrounding spaces" do
        make_request(scheduler: "  second COUNSELOR ", dry_run: false)
        expect(created_meeting.scheduler).to eq(counselor)
      end

      it "is the caller for me" do
        make_request(scheduler: "me", dry_run: false)
        expect(created_meeting.scheduler).to eq(user)
      end

      it "is no one for unassigned" do
        make_request(scheduler: "unassigned", dry_run: false)
        expect(response).to have_http_status(:created)
        expect(created_meeting.scheduler).to be_nil
      end

      it "refuses someone outside the bishopric, listing who can be named" do
        make_request(scheduler: users(:sunny_clerk).name, dry_run: false)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]["message"]).to eq(
          "No bishopric member is named Sunny Clerk User. Use \"me\", \"unassigned\", Second Counselor or " \
          "Sunny Bishopric User."
        )
        expect(created_meeting).to be_nil
      end

      it "refuses a bishopric member of another unit" do
        make_request(scheduler: users(:pleasant_one).name)
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "refuses a name shared by two bishopric members" do
        counselor.update!(first_name: "Sunny Bishopric", last_name: "User")
        make_request(scheduler: "Sunny Bishopric User")

        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]["message"]).to start_with("More than one bishopric member is named Sunny Bishopric User")
      end

      it "refuses a value that isn't text" do
        make_request(scheduler: ["me"])
        expect(response).to have_http_status(:unprocessable_content)
      end

      context "with a music leader" do
        let(:user) { users(:sunny_music) }

        it "may create a meeting, unassigned by default" do
          make_request(dry_run: false)
          expect(response).to have_http_status(:created)
          expect(created_meeting.scheduler).to be_nil
        end

        it "can't choose a scheduler, creating nothing" do
          ["me", "unassigned", "Second Counselor"].each do |scheduler|
            expect { make_request(scheduler: scheduler, dry_run: false) }.not_to change(::Meeting, :count)
            expect(response).to have_http_status(:forbidden)
          end
        end
      end

      context "with a clerk" do
        let(:user) { users(:sunny_clerk) }

        it "may name a bishopric member" do
          make_request(scheduler: "Second Counselor", dry_run: false)
          expect(created_meeting.scheduler).to eq(counselor)
        end
      end
    end

    context "with a read-only token" do
      let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

      it "is forbidden, creating nothing" do
        expect { make_request(dry_run: false) }.not_to change(::Meeting, :count)
        expect(response).to have_http_status(:forbidden)
        expect(json["error"]["code"]).to eq("insufficient_scope")
      end
    end

    context "with a program user, whose role can't create meetings" do
      let(:user) { users(:sunny_program) }
      # The token was created while the user's role could write, and the role has since changed.
      let(:api_token) { ::ApiToken.create!(user: user, name: "Old token").tap { it.update!(scopes: %w[read write]) } }

      it "is forbidden, creating nothing" do
        expect { make_request(dry_run: false) }.not_to change(::Meeting, :count)
        expect(response).to have_http_status(:forbidden)
        expect(json["error"]["code"]).to eq("forbidden")
      end
    end
  end
end
