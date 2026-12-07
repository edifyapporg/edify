require "rails_helper"

RSpec.describe "API v1 member pauses" do
  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read_write") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:json) { response.parsed_body }
  let(:member) { members(:bartell_randal) }

  around { |example| travel_to(Date.new(2026, 12, 7)) { example.run } }

  def make_request(**params)
    post "/api/v1/members/pause", params: { member: "Bartell, Randal", paused_until: "2027-03-01" }.merge(params).to_json,
                                  headers: headers.merge("Content-Type" => "application/json")
  end

  describe "POST /api/v1/members/pause" do
    it "previews by default, giving only the name and pause date, and saves nothing" do
      make_request

      expect(response).to have_http_status(:ok)
      expect(json).to eq(
        "dry_run" => true,
        "changes" => [{ "action" => "update", "record" => "member_pause",
                        "before" => { "member" => "Bartell, Randal", "paused_until" => nil },
                        "after" => { "member" => "Bartell, Randal", "paused_until" => "2027-03-01" } }],
        "pause" => { "member" => "Bartell, Randal", "paused_until" => "2027-03-01" }
      )
      expect(member.reload.paused_until).to be_nil
    end

    it "pauses the member when dry_run is false, recording who and when as the web app does, and logs it" do
      allow(::Rails.logger).to receive(:info).and_call_original

      make_request(member: "  bartell,  randal ", dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(member.reload).to have_attributes(paused_until: Date.new(2027, 3, 1), paused_on: Date.new(2026, 12, 7),
                                               paused_by: user.id)
      expect(::Rails.logger).to have_received(:info)
        .with("[write] via=api client=api_token:#{api_token.id} user_id=#{user.id} action=update member_id=#{member.id}")
    end

    it "ends a pause given null" do
      member.update!(paused_until: Date.new(2027, 1, 1), paused_on: Date.new(2026, 11, 1), paused_by: user.id)

      make_request(paused_until: nil, dry_run: false)

      expect(json["changes"].sole["after"]).to eq("member" => "Bartell, Randal", "paused_until" => nil)
      expect(member.reload).to have_attributes(paused_until: nil, paused_on: nil, paused_by: nil)
    end

    it "changes nothing when ending a pause that isn't in effect" do
      make_request(paused_until: nil, dry_run: false)
      expect(json["changes"]).to eq([])
    end

    it "changes nothing, keeping who set it, when the same pause is given again" do
      member.update!(paused_until: Date.new(2027, 3, 1), paused_on: Date.new(2026, 11, 1), paused_by: 999)

      make_request(dry_run: false)

      expect(json["changes"]).to eq([])
      expect(member.reload).to have_attributes(paused_on: Date.new(2026, 11, 1), paused_by: 999)
    end

    it "never returns other member data" do
      make_request
      expect(response.body).not_to include(member.phone_number, member.email, "birth", %("id"))
    end

    [
      [{ paused_until: "2026-12-07" }, "paused_until must be after today."],
      [{ paused_until: "2029-01-01" }, "paused_until must be no later than 2028-12-07."],
      [{ paused_until: "March 1" }, "paused_until must be a date written as YYYY-MM-DD, or null."],
      [{ member: "" }, "member must be the member's name, as search_members gives it."],
      [{ member: 4 }, "member must be the member's name, as search_members gives it."],
    ].each do |params, message|
      it "refuses #{params}, saving nothing" do
        make_request(**params, dry_run: false)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]).to include("code" => "invalid_request", "message" => message)
        expect(member.reload.paused_until).to be_nil
      end
    end

    it "requires paused_until, so a missing date never ends a pause" do
      post "/api/v1/members/pause", params: { member: "Bartell, Randal" }.to_json,
                                    headers: headers.merge("Content-Type" => "application/json")

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "message")).to start_with("paused_until is required")
    end

    it "is not found for a name matching no member of the unit" do
      make_request(member: members(:hill_waylon).name.reverse)
      expect(response).to have_http_status(:not_found)
    end

    it "refuses a name shared by two members" do
      units(:sunny_hills).members.create!(name: "Bartell, Randal", gender: :male, birth_year: 1960,
                                          synced_on: member.synced_on)

      make_request(dry_run: false)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "message")).to start_with("More than one member is named Bartell, Randal")
      expect(member.reload.paused_until).to be_nil
    end

    context "with a leader from another unit" do
      let(:user) { users(:pleasant_one) }

      it "can't find the first unit's member" do
        make_request(dry_run: false)

        expect(response).to have_http_status(:not_found)
        expect(member.reload.paused_until).to be_nil
      end
    end

    context "with a read-only token" do
      let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read") }

      it "is forbidden" do
        make_request(dry_run: false)
        expect(response).to have_http_status(:forbidden)
      end
    end

    %i[sunny_clerk sunny_music].each do |role_user|
      context "with #{role_user}, who can't pause invitations in the web app either" do
        let(:user) { users(role_user) }

        it "is forbidden" do
          make_request(dry_run: false)

          expect(response).to have_http_status(:forbidden)
          expect(member.reload.paused_until).to be_nil
        end
      end
    end
  end
end
