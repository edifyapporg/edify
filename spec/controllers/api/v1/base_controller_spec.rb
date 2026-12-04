require "rails_helper"

# The write helpers every write endpoint shares (docs/api.md, "Writes"), exercised through a stand-in write action.
RSpec.describe Api::V1::BaseController, type: :controller do
  controller(described_class) do
    before_action :require_write_scope!

    def create
      skip_authorization
      render json: { dry_run: dry_run? }
    end
  end

  let(:user) { users(:sunny_bishopric) }
  let(:read_token) { ::ApiToken.create!(user: user, name: "Reader") }
  let(:write_token) { ::ApiToken.create!(user: user, name: "Writer", access: "read_write") }

  before { request.headers["Authorization"] = "Bearer #{write_token.plaintext_token}" }

  describe "#require_write_scope!" do
    it "refuses a read-only token with insufficient_scope" do
      request.headers["Authorization"] = "Bearer #{read_token.plaintext_token}"
      post :create

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body).to eq(
        "error" => { "code" => "insufficient_scope",
                     "message" => "This API token can only read. Create one with read and write access under " \
                                  "Settings > API Tokens." }
      )
    end

    it "lets a write token through" do
      post :create
      expect(response).to have_http_status(:ok)
    end
  end

  describe "#dry_run?" do
    it "defaults to true, so a write only previews unless told otherwise" do
      post :create
      expect(response.parsed_body).to eq("dry_run" => true)
    end

    it "reads JSON booleans" do
      post :create, body: { dry_run: false }.to_json, as: :json
      expect(response.parsed_body).to eq("dry_run" => false)

      post :create, body: { dry_run: true }.to_json, as: :json
      expect(response.parsed_body).to eq("dry_run" => true)
    end

    it "reads the strings true and false" do
      post :create, params: { dry_run: "false" }
      expect(response.parsed_body).to eq("dry_run" => false)
    end

    it "refuses anything else, rather than guessing" do
      %w[0 1 no yes False].each do |value|
        post :create, params: { dry_run: value }
        expect(response).to have_http_status(:unprocessable_content), "expected #{value.inspect} to be refused"
        expect(response.parsed_body).to eq(
          "error" => { "code" => "invalid_request", "message" => "dry_run must be true or false." }
        )
      end
    end
  end
end
