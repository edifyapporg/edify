require "rails_helper"

RSpec.describe Talks::RenameSpeaker do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:member) { members(:predovic_mohamed) }
  let!(:later) { talk(on: Date.new(2026, 3, 1), speaker: "Bro. Predovic") }
  let!(:earlier) { talk(on: Date.new(2026, 1, 4), speaker: "Bro. Predovic") }
  let!(:elsewhere) { talk(on: Date.new(2026, 1, 4), speaker: "Bro. Predovic", in_unit: units(:pleasant_forest)) }

  def talk(on:, speaker:, in_unit: unit)
    meeting = in_unit.meetings.find_or_create_by!(date: on) { |m| m.meeting_type = :sacrament_meeting }
    meeting.talks.create!(speaker_name: speaker, topic: "Faith")
  end

  def rename(speaker: "Bro. Predovic", new_speaker: "Predovic, Mohamed", dry_run: true)
    described_class.call(user: user, speaker: speaker, new_speaker: new_speaker, dry_run: dry_run, via: "mcp",
                         client: "app-uid")
  end

  it "previews renaming every unlinked talk that gives the name, oldest first, saving nothing" do
    result = rename

    expect(result).not_to be_refused
    expect(result.body).to eq(
      dry_run: true, speaker: "Bro. Predovic", new_speaker: "Predovic, Mohamed", member_match: "one",
      changes: [
        { action: "update", record: "talk", date: "2026-01-04",
          before: { position: 1, speaker: "Bro. Predovic", purpose: nil, topic: "Faith" },
          after: { position: 1, speaker: "Predovic, Mohamed", purpose: nil, topic: "Faith" } },
        { action: "update", record: "talk", date: "2026-03-01",
          before: { position: 1, speaker: "Bro. Predovic", purpose: nil, topic: "Faith" },
          after: { position: 1, speaker: "Predovic, Mohamed", purpose: nil, topic: "Faith" } },
      ]
    )
    expect([earlier, later].map { it.reload.speaker_name }).to all(eq("Bro. Predovic"))
  end

  it "renames the talks, links them to the member and logs each one" do
    allow(Rails.logger).to receive(:info)

    result = rename(dry_run: false)

    expect(result.body).to include(dry_run: false, member_match: "one")
    expect([earlier, later].map(&:reload)).to all(have_attributes(speaker_name: "Predovic, Mohamed", member: member))
    expect(elsewhere.reload.speaker_name).to eq("Bro. Predovic")
    [earlier, later].each do |talk|
      expect(Rails.logger).to have_received(:info)
        .with("[write] via=mcp client=app-uid user_id=#{user.id} action=update talk_id=#{talk.id}")
    end
  end

  it "leaves alone a talk of that name already linked to a member" do
    earlier.update_column(:member_id, member.id)

    expect(rename.body[:changes].pluck(:date)).to eq(["2026-03-01"])
  end

  it "says when the new name matches no member, and renames the talks all the same" do
    result = rename(new_speaker: " Predovic,   Mo ", dry_run: false)

    expect(result.body).to include(new_speaker: "Predovic, Mo", member_match: "none")
    expect(later.reload).to have_attributes(speaker_name: "Predovic, Mo", member: nil)
  end

  it "refuses a name no unlinked talk gives" do
    result = rename(speaker: "Bro. Nobody")

    expect(result.code).to eq(:not_found)
    expect(result.error).to eq("No talk in the ward that matches no member gives the speaker name Bro. Nobody. " \
                               "list_unmatched_speakers lists the names as the talks give them.")
  end

  [
    [{ speaker: "  " }, "speaker must be the name the talks give now."],
    [{ new_speaker: 5 }, "new_speaker must be the name to give the talks instead."],
    [{ new_speaker: " Bro.  Predovic" }, "new_speaker is the name the talks already give."],
  ].each do |arguments, message|
    it "refuses #{arguments}" do
      result = rename(**arguments)

      expect(result.error).to eq(message)
      expect(later.reload.speaker_name).to eq("Bro. Predovic")
    end
  end
end
