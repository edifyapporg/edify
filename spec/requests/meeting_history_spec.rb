require "rails_helper"

# Every way of changing a meeting records who made the change and how (Meeting's has_paper_trail).
RSpec.describe "The history of changes to meetings" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }
  let(:api_token) { ApiToken.create!(user: user, name: "Script", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }

  def last_change
    version = meeting.versions.last
    version.attributes.symbolize_keys.slice(:event, :whodunnit, :via, :client)
           .merge(object_changes: version.object_changes.except("updated_at"))
  end

  def assign_organist(name)
    patch update_contributors_meeting_path(meeting), params: { meeting: { organist_name: name } }, as: :turbo_stream
  end

  before { meeting }

  it "credits a change on the website to the user signed in" do
    login_as user, scope: :user

    expect { assign_organist("Lee, Ann") }.to change { meeting.versions.count }.by(1)
    expect(last_change).to eq(event: "update", whodunnit: user.id.to_s, via: "web", client: nil,
                              object_changes: { "organist_name" => [nil, "Lee, Ann"] })
  end

  it "credits a change made while impersonating to the admin" do
    admin = users(:admin)
    login_as admin, scope: :user
    post impersonate_start_path(user)

    assign_organist("Lee, Ann")

    expect(last_change).to include(whodunnit: admin.id.to_s, via: "web")
  end

  it "credits a change in the admin area to the admin" do
    admin = users(:admin)
    login_as admin, scope: :user

    patch "/madmin/meetings/#{meeting.id}", params: { meeting: { meeting_type: "testimony_meeting" } }

    expect(last_change).to include(whodunnit: admin.id.to_s, via: "web",
                                   object_changes: { "meeting_type" => %w[sacrament_meeting testimony_meeting] })
  end

  it "credits a change through the API to the token and its owner" do
    patch "/api/v1/meetings/2027-01-31", params: { organist: "Lee, Ann", dry_run: false }, headers: auth, as: :json

    expect(last_change).to include(whodunnit: user.id.to_s, via: "api", client: "api_token:#{api_token.id}")
  end

  describe "through MCP" do
    before { host! "localhost" }

    it "credits a change to the app and the user it acts for" do
      mcp_call("update_meeting", date: "2027-01-31", organist: "Lee, Ann", dry_run: false)

      expect(last_change).to include(event: "update", whodunnit: user.id.to_s, via: "mcp",
                                     client: "api_token:#{api_token.id}")
    end

    it "records nothing for a preview" do
      expect { mcp_call("update_meeting", date: "2027-01-31", organist: "Lee, Ann") }
        .not_to(change(PaperTrail::Version, :count))
    end

    it "credits planned and imported meetings" do
      mcp_call("plan_meetings", from: "2027-02-07", to: "2027-02-07", meeting_type: "sacrament_meeting", dry_run: false)
      mcp_call("import_meetings", meetings: [{ date: "2020-03-01", meeting_type: "sacrament_meeting" }], dry_run: false)

      created = unit.meetings.where(date: ["2027-02-07", "2020-03-01"]).flat_map(&:versions)
      expect(created).to contain_exactly(
        have_attributes(event: "create", whodunnit: user.id.to_s, via: "mcp"),
        have_attributes(event: "create", whodunnit: user.id.to_s, via: "mcp")
      )
    end
  end
end
