require "rails_helper"

RSpec.describe "API v1 hymns" do
  let(:user) { users(:sunny_bishopric) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:json) { response.parsed_body }

  def make_request(params = {}, request_headers = headers)
    get api_v1_hymns_path, params: params, headers: request_headers
  end

  describe "GET /api/v1/hymns" do
    it "finds hymns whose title has every word of q" do
      make_request(q: "firm foundation")

      expect(response).to have_http_status(:ok)
      expect(json).to eq(
        "query" => "firm foundation",
        "limit" => 50,
        "hymns" => [{ "number" => 85, "title" => "How Firm a Foundation", "song_title" => "How Firm a Foundation #85",
                      "last_sung" => nil }]
      )
    end

    it "finds a hymn by number" do
      make_request(q: "#166")
      expect(json["hymns"]).to eq([{ "number" => 166, "title" => "Abide with Me!", "song_title" => "Abide with Me! #166",
                                     "last_sung" => nil }])
    end

    it "gives when the unit last sang each hymn" do
      meeting = users(:sunny_bishopric).unit.meetings.create!(date: Date.current - 14, meeting_type: :sacrament_meeting)
      meeting.songs.create!(song_type: :closing_hymn, title: "how firm a  foundation #85")

      make_request(q: "firm foundation")

      expect(json["hymns"].sole["last_sung"]).to eq((Date.current - 14).iso8601)
    end

    it "lists hymns in number order up to the limit without q" do
      make_request(limit: 3)

      expect(json).to include("query" => nil, "limit" => 3)
      expect(json["hymns"].pluck("number")).to eq(::Edify::Hymns.database.first(3).map(&:first))
    end

    it "can list the whole hymnbook, since the limit has no maximum" do
      make_request(limit: 100_000_000_000_000_000_000)
      expect(json["hymns"].size).to eq(::Edify::Hymns.database.size)
    end

    [{ q: "" }, { q: "   " }, { q: "x" * 101 }, { q: ["firm"] }].each do |params|
      it "rejects q #{params[:q].inspect.truncate(20)}" do
        make_request(params)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]).to eq("code" => "invalid_request", "message" => "q must be from 1 to 100 characters.")
      end
    end

    [{ limit: 0 }, { limit: "ten" }, { limit: "-5" }].each do |params|
      it "rejects #{params}" do
        make_request(params)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]).to eq("code" => "invalid_request",
                                    "message" => "limit must be a whole number of at least 1.")
      end
    end

    it "ignores a unit id supplied in the request" do
      make_request(q: "85", unit_id: units(:pleasant_forest).id)
      expect(json["hymns"].pluck("number")).to eq([85])
    end

    %i[sunny_clerk sunny_music sunny_program pleasant_one].each do |role_user|
      context "with #{role_user}" do
        let(:user) { users(role_user) }

        it "is allowed, since every role sees songs on the meetings page" do
          make_request(q: "85")
          expect(response).to have_http_status(:ok)
        end
      end
    end

    context "without a token" do
      it "is unauthorized" do
        make_request({}, {})
        expect(response).to have_http_status(:unauthorized)
        expect(json["error"]["code"]).to eq("invalid_token")
      end
    end

    context "with a revoked token" do
      it "is unauthorized" do
        api_token.revoke!
        make_request
        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
