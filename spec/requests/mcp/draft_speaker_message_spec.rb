require "rails_helper"

RSpec.describe "MCP draft_speaker_message" do
  include McpHelpers

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Claude Code") }
  let(:auth) { { "Authorization" => "Bearer #{api_token.plaintext_token}" } }
  let(:content) { mcp_result["structuredContent"] }
  let!(:adult) { create_member("Zzlee, Ann", 1980) }

  # Pins the speaking times and dates below.
  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  before { host! "localhost" }

  def create_member(name, birth_year, in_unit: unit, **attributes)
    in_unit.members.create!(name: name, gender: :female, birth_year: birth_year, synced_on: in_unit.last_synced_on,
                            phone_number: "303-555-0100", email: "member@example.com", **attributes)
  end

  def plan_talk(member, date, **attributes)
    meeting = unit.meetings.create!(date: date, meeting_type: :sacrament_meeting)
    meeting.talks.create!(speaker_name: member.name, **attributes)
  end

  # Puts a member in a household with a parent who can be reached both ways.
  def add_parent(child)
    parent = unit.members.create!(name: "Zzlee, Pat", gender: :male, birth_year: 1979, synced_on: unit.last_synced_on,
                                  phone_number: "303-555-0199", email: "parent@example.com")
    household = unit.households.create!(name: "Zzlee, Pat")
    household.household_members.create!(name: parent.name, member: parent, position: 0, parent: true)
    household.household_members.create!(name: child.name, member: child, position: 1, listed_age: 9)
  end

  it "drafts an invitation for a date before a talk is planned" do
    mcp_call("draft_speaker_message", member: "zzlee, ann", date: "2026-06-28")

    expect(mcp_result["isError"]).to be(false)
    expect(content.except("email")).to eq(
      "member" => "Zzlee, Ann", "message" => "invitation", "date" => "2026-06-28", "talk" => nil,
      "paused_until" => nil,
      "text" => "Hi Sister Zzlee, this is Brother #{user.last_name} from the bishopric.\n" \
                "We would like to invite you to speak in Sacrament Meeting on Sunday, June 28. You would speak for " \
                "8 to 10 minutes. Are you in town and available to speak that day? We would love to hear from you."
    )
    expect(content["email"]["subject"]).to eq("You've been invited to speak in Sacrament Meeting!")
    expect(content["email"]["body"]).to start_with("Dear Ann,").and end_with("Sincerely,\nThe Bishopric")
  end

  it "asks when the member could speak when no date is given and no talk is planned" do
    mcp_call("draft_speaker_message", member: "Zzlee, Ann")

    expect(content).to include("date" => nil, "talk" => nil)
    expect(content["text"]).to include("Are you available to speak?")
  end

  it "uses the member's next planned talk, not a past one" do
    plan_talk(adult, "2026-06-07", topic: "Past")
    plan_talk(adult, "2026-07-26", topic: "Later")
    plan_talk(adult, "2026-07-12", topic: "Hope", purpose: "New Ward Member")

    mcp_call("draft_speaker_message", member: "Zzlee, Ann")

    expect(content).to include("date" => "2026-07-12",
                               "talk" => { "purpose" => "New Ward Member", "topic" => "Hope" })
    expect(content["email"]["body"]).to include("Sunday, July 12", "your assigned topic is Hope", "New Ward Member")
  end

  it "drafts a reminder for the talk on the date given" do
    plan_talk(adult, "2026-07-12", topic: "Hope")
    plan_talk(adult, "2026-07-26", topic: "Later")

    mcp_call("draft_speaker_message", member: "Zzlee, Ann", message: "reminder", date: "2026-07-26")

    expect(content).to include("message" => "reminder", "date" => "2026-07-26")
    expect(content["text"]).to include("A friendly reminder", "Your topic is Later.")
  end

  it "doesn't take a later talk for one on the date given" do
    plan_talk(adult, "2026-07-26", topic: "Later")

    mcp_call("draft_speaker_message", member: "Zzlee, Ann", date: "2026-07-12")
    expect(content).to include("date" => "2026-07-12", "talk" => nil)

    mcp_call("draft_speaker_message", member: "Zzlee, Ann", message: "reminder", date: "2026-07-12")
    expect(mcp_result["isError"]).to be(true)
  end

  it "refuses guidance or a reminder without a talk to be about" do
    mcp_call("draft_speaker_message", member: "Zzlee, Ann", message: "reminder")
    expect(mcp_error_text).to eq("Zzlee, Ann doesn't have an upcoming talk, so only an invitation can be drafted.")

    mcp_call("draft_speaker_message", member: "Zzlee, Ann", message: "guidance", date: "2026-07-12")
    expect(mcp_error_text)
      .to eq("Zzlee, Ann doesn't have a talk planned on 2026-07-12, so only an invitation can be drafted.")
  end

  it "says when the member's invitations are paused" do
    adult.update!(paused_until: Date.new(2026, 9, 1))
    mcp_call("draft_speaker_message", member: "Zzlee, Ann")
    expect(content["paused_until"]).to eq("2026-09-01")
  end

  # Ages this year: 10 and 15. Neither has a phone or email, so the website's version would go to the parent.
  { "child" => 2016, "youth" => 2011 }.each do |category, birth_year|
    %w[invitation guidance reminder].each do |message|
      it "never names a #{category}'s parent in the #{message}, or gives contact details" do
        speaker = create_member("Zzlee, Junia", birth_year, phone_number: nil, email: nil)
        add_parent(speaker)
        plan_talk(speaker, "2026-07-12", topic: "Hope")

        mcp_call("draft_speaker_message", member: "Zzlee, Junia", message: message)

        expect(content["text"]).to start_with(category == "child" ? "Hi Junia and family," : "Hi Junia,")
        expect(content["email"]["body"]).to start_with(category == "child" ? "Dear Junia and family," : "Dear Junia,")
        expect(response.body).not_to include("Pat", "Brother Zzlee", "303-555", "@example.com")
      end
    end
  end

  it "words a youth's message the same whether or not Edify has contact details" do
    speaker = create_member("Zzlee, Junia", 2011, phone_number: nil, email: nil)
    add_parent(speaker)
    mcp_call("draft_speaker_message", member: "Zzlee, Junia")
    without_details = mcp_result["structuredContent"]

    speaker.update!(phone_number: "303-555-0142", email: "junia@example.com")
    mcp_call("draft_speaker_message", member: "Zzlee, Junia")

    expect(mcp_result["structuredContent"]).to eq(without_details)
  end

  it "refuses a name that matches no member of the ward, or several" do
    create_member("Zzother, Ward", 1980, in_unit: units(:pleasant_forest))
    mcp_call("draft_speaker_message", member: "Zzother, Ward")
    expect(mcp_error_text).to start_with("No member of the ward is named Zzother, Ward.")

    create_member("Zzlee, Ann", 1955)
    mcp_call("draft_speaker_message", member: "Zzlee, Ann")
    expect(mcp_error_text).to start_with("More than one member is named Zzlee, Ann")
  end

  it "refuses a date that is past or not real" do
    mcp_call("draft_speaker_message", member: "Zzlee, Ann", date: "2026-06-14")
    expect(mcp_error_text).to eq("date must be today or later.")

    mcp_call("draft_speaker_message", member: "Zzlee, Ann", date: "2026-06-31")
    expect(mcp_error_text).to eq("2026-06-31 is not a real date. Use YYYY-MM-DD.")
  end

  [{}, { member: "Zzlee, Ann", message: "thanks" }, { member: "Zzlee, Ann", unit_id: 2 }].each do |arguments|
    it "refuses #{arguments} by its schema" do
      mcp_call("draft_speaker_message", **arguments)
      expect(mcp_error_text).to match(/\A(Invalid|Missing required) arguments/)
    end
  end

  context "with a clerk role" do
    let(:user) { users(:sunny_clerk) }

    it "drafts the message, as the Talks page does for clerks" do
      mcp_call("draft_speaker_message", member: "Zzlee, Ann")
      expect(mcp_result["isError"]).to be(false)
    end
  end

  context "with a music role" do
    let(:user) { users(:sunny_music) }

    it "answers with a tool error" do
      mcp_call("draft_speaker_message", member: "Zzlee, Ann")
      expect(mcp_error_text).to eq("Your Edify role does not have access to this.")
    end
  end
end
