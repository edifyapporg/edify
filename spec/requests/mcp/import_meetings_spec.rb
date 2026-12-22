require "rails_helper"

RSpec.describe "MCP import_meetings" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code", access: "read_write") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:fast_sunday) { { date: "2026-05-03", meeting_type: "testimony_meeting" } }
  let(:sacrament_meeting) do
    { date: "2026-05-10", meeting_type: "sacrament_meeting", talks: [{ speaker: "Bartell, Randal", topic: nil }],
      songs: { opening_hymn: 2, prelude: ["Air"] } }
  end

  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  before { host! "localhost" }

  def import(meetings = [sacrament_meeting, fast_sunday], **arguments)
    mcp_call("import_meetings", meetings: meetings, **arguments)
  end

  def counts
    [::Meeting.count, ::Talk.count, ::Song.count]
  end

  it "previews by default, creating nothing" do
    expect { import }.not_to(change { counts })

    expect(mcp_result["isError"]).to be(false)
    content = mcp_result["structuredContent"]
    expect(content.keys).to eq(%w[dry_run meetings skipped])
    expect(content["dry_run"]).to be(true)
    expect(content["meetings"].pluck("date")).to eq(%w[2026-05-03 2026-05-10])
    expect(content["meetings"].last["changes"].pluck("record", "action", "member_match", "hymn_match"))
      .to eq([["meeting", "create", nil, nil], ["talk", "create", "one", nil], ["song", "create", nil, "one"],
              ["song", "create", nil, nil]])
  end

  it "imports the meetings when dry_run is false, logging the dates but not the speakers" do
    allow(::Rails.logger).to receive(:info).and_call_original

    expect { import(dry_run: false) }.to change(::Meeting, :count).by(2).and change(::Talk, :count).by(1)

    expect(unit.meetings.find_by!(date: Date.new(2026, 5, 10)).songs.map(&:title))
      .to contain_exactly("The Spirit of God #2", "Air")
    expect(::Rails.logger).to have_received(:info).with(
      "[mcp] tool=import_meetings user_id=#{user.id} token=api_token:#{api_token.id} " \
      'arguments={"dates":["2026-05-10","2026-05-03"],"dry_run":false}'
    )
  end

  it "imports a meeting's prayers and other contributors" do
    import([fast_sunday.merge(opening_prayer: "Doe, Jane", organist: nil)], dry_run: false)

    expect(mcp_result["structuredContent"]["meetings"].sole["changes"].sole["after"]["contributors"])
      .to include("opening_prayer" => "Doe, Jane", "organist" => nil)
    expect(unit.meetings.find_by!(date: Date.new(2026, 5, 3)).opening_prayer_name).to eq("Doe, Jane")
  end

  it "skips a date the ward already has a meeting on" do
    import(dry_run: false)
    import([fast_sunday], dry_run: false)

    expect(mcp_result["structuredContent"]).to eq("dry_run" => false, "meetings" => [],
                                                  "skipped" => [{ "date" => "2026-05-03",
                                                                  "meeting_type" => "testimony_meeting" }])
  end

  it "passes on a refusal for the assistant to explain, importing nothing" do
    expect { import([fast_sunday, fast_sunday.merge(date: "2026-06-21")], dry_run: false) }.not_to(change { counts })

    expect(mcp_result["isError"]).to be(true)
    expect(mcp_error_text).to eq("Nothing was imported, because 1 of the 2 meetings can't be. Meeting 2 " \
                                 "(2026-06-21): The date is in the future, and only past meetings can be imported.")
  end

  [
    { meetings: [] },
    { meetings: [{ date: "2026-05-03" }] },
    { meetings: [{ date: "2026-05-03", meeting_type: "fast_sunday" }] },
    { meetings: [{ date: "2026-05-03", meeting_type: "sacrament_meeting", scheduler: "me" }] },
    { meetings: [{ date: "2026-05-03", meeting_type: "sacrament_meeting", opening_prayer: 5 }] },
    { meetings: [{ date: "2026-05-03", meeting_type: "sacrament_meeting", talks: [{ topic: "Faith" }] }] },
    { meetings: [{ date: "2026-05-03", meeting_type: "sacrament_meeting", songs: { anthem: 1 } }] },
    { meetings: [{ date: "2026-05-03", meeting_type: "testimony_meeting" }], unit_id: 2 },
  ].each do |arguments|
    it "refuses #{arguments.to_s.truncate(90)} by its schema, importing nothing" do
      expect { mcp_call("import_meetings", **arguments, dry_run: false) }.not_to(change { counts })
      expect(mcp_result["isError"]).to be(true)
      expect(mcp_error_text).to match(/\A(Invalid|Missing required) arguments/)
    end
  end

  context "with a read-only connection" do
    let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

    it "says how to allow changes, importing nothing" do
      expect { import(dry_run: false) }.not_to(change { counts })
      expect(mcp_error_text).to start_with("This connection to Edify is read-only")
    end
  end

  context "with a music leader" do
    let(:user) { users(:sunny_music) }

    it "may import meetings with their songs" do
      expect { import([fast_sunday, sacrament_meeting.except(:talks)], dry_run: false) }
        .to change(::Meeting, :count).by(2)
    end

    it "can't import talks, importing nothing" do
      expect { import(dry_run: false) }.not_to(change { counts })
      expect(mcp_error_text).to eq("Your Edify role can't add talks. Import the meetings without their talks.")
    end
  end

  context "with a clerk" do
    let(:user) { users(:sunny_clerk) }

    it "can't import songs, importing nothing" do
      expect { import(dry_run: false) }.not_to(change { counts })
      expect(mcp_error_text).to eq("Your Edify role can't add songs. Import the meetings without their songs.")
    end
  end

  context "with a role that can't create meetings" do
    let(:user) { users(:sunny_program) }
    let(:api_token) { ::ApiToken.create!(user: user, name: "Old token").tap { it.update!(scopes: %w[read write]) } }

    it "is refused, importing nothing" do
      expect { import(dry_run: false) }.not_to(change { counts })
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end
end
