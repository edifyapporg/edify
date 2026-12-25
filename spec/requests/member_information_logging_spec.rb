require "rails_helper"

# Member information must not reach the logs or Scout's error reports, whatever fields a form has.
RSpec.describe "Keeping member information out of logs and error reports" do
  let(:secret) { "Zz-Private" }
  let(:user) { users(:sunny_bishopric) }
  let(:member) { user.unit.members.first }
  let(:meeting) { user.unit.meetings.joins(:talks).first }

  before { login_as user, scope: :user }

  # Everything Rails writes to the log during the block, at the level production uses.
  def logged
    output = StringIO.new
    logger = ActiveSupport::TaggedLogging.new(Logger.new(output, level: :info))
    Rails.logger.broadcast_to(logger)
    yield
    output.string
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end

  def error_report(env)
    error = StandardError.new("Failed").tap { it.set_backtrace([]) }
    ScoutApm::ErrorService::ErrorRecord.new(ScoutApm::Agent.instance.context, error, env)
  end

  {
    "an import" => -> { post "/import_jobs", params: { import_job: { kind: "both", individuals_data: secret, households_data: secret } } },
    "a new member" => -> { post "/members", params: { member: { name: secret, email: secret, birth_year: secret } } },
    "a note" => -> { post "/members/#{member.id}/notes", params: { note: { date: "12/25/2026", content: secret } } },
    "a talk" => -> { post "/meetings/#{meeting.id}/talks", params: { talk: { speaker_name: secret, topic: secret } }, as: :turbo_stream },
    "a meeting's contributors" => -> { patch "/meetings/#{meeting.id}/update_contributors", params: { meeting: { presider_name: secret } }, as: :turbo_stream },
    "a field added to a form later" => -> { post "/members", params: { member: { name: "Doe, Jane", nickname: secret } } },
    "a search of members" => -> { get "/members", params: { q: { name_cont: secret } } },
    "a search of talks" => -> { get "/talks", params: { q: { speaker_name_cont: secret } } },
    "a speaker lookup" => -> { get "/unit/speaker_last_spoke", params: { name: secret, date: "2026-12-27" }, as: :turbo_stream },
    "a sign-up" => -> { post "/users", params: { user: { name: secret, email: "#{secret}@example.com" } } },
  }.each do |request, send_request|
    it "keeps #{request} out of the log" do
      log = logged { instance_exec(&send_request) }

      expect(log).to include("Processing by")
      expect(log).not_to include(secret)
    end
  end

  %w[speaker new_speaker topic purpose member scheduler presider conductor chorister organist opening_prayer
     closing_prayer].each do |field|
    it "keeps the API's #{field} out of the log" do
      token = ApiToken.create!(user: user, name: "Script", access: "read_write").plaintext_token
      log = logged do
        post "/api/v1/meetings/2026-12-27/talks", params: { field => secret }.to_json,
                                                  headers: { "Authorization" => "Bearer #{token}",
                                                             "Content-Type" => "application/json" }
      end

      expect(log).to include("Processing by")
      expect(log).not_to include(secret)
    end
  end

  it "keeps parameters and query strings out of an error report, but says which page failed" do
    params = { "controller" => "members", "action" => "index", "q" => { "name_cont" => secret },
               "import_job" => { "individuals_data" => secret }, "password_confirmation" => secret, "page" => "2" }
    report = error_report(
      "action_dispatch.request.parameters" => params.with_indifferent_access,
      "rack.url_scheme" => "https", "SERVER_NAME" => "www.example.com", "SERVER_PORT" => "443",
      "REQUEST_URI" => "/members?q%5Bname_cont%5D=#{secret}",
      "HTTP_REFERER" => "https://www.example.com/members?q%5Bname_cont%5D=#{secret}"
    )

    expect(report.request_uri).to eq("https://www.example.com/members")
    expect(report.environment["HTTP_REFERER"]).to eq("https://www.example.com/members")
    expect(report.request_params.to_h.symbolize_keys).to include(page: "2", q: "[FILTERED]", import_job: "[FILTERED]")
    expect(report.request_params.to_s).not_to include(secret)
  end

  it "reports an error that had no request, as in a job" do
    expect(error_report({}).request_params).to be_nil
  end
end
