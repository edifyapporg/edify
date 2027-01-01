require "rails_helper"

RSpec.describe ::Meetings::Import do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:dry_run) { true }
  let(:fast_sunday) { { date: "2026-05-03", meeting_type: "testimony_meeting" } }
  let(:sacrament_meeting) do
    {
      date: "2026-05-10", meeting_type: "sacrament_meeting",
      talks: [{ speaker: "Bartell, Randal", topic: "Faith", purpose: "Youth Speaker" }, { speaker: "Doe, Jane" }],
      songs: { opening_hymn: 85, sacrament_hymn: "how firm a foundation", musical_number: "An Arrangement" },
    }
  end
  let(:meetings) { [sacrament_meeting, fast_sunday] }
  let(:no_contributors) do
    { presider: nil, conductor: nil, chorister: nil, organist: nil, opening_prayer: nil, closing_prayer: nil }
  end

  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  def import(meetings = self.meetings)
    described_class.call(user: user, meetings: meetings, dry_run: dry_run, via: "mcp", client: "api_token:1")
  end

  it "previews every meeting with its talks and songs, in date order, saving nothing" do
    result = nil
    expect { result = import }.not_to(change { [::Meeting.count, ::Talk.count, ::Song.count] })

    expect(result).not_to be_refused
    expect(result.body[:dry_run]).to be(true)
    expect(result.body[:skipped]).to eq([])
    fast, sacrament = result.body[:meetings]
    expect(fast).to eq(date: Date.new(2026, 5, 3), changes: [
                         { action: "create", record: "meeting", before: nil,
                           after: { date: Date.new(2026, 5, 3), meeting_type: "testimony_meeting", scheduler: nil,
                                    contributors: no_contributors } },
                       ])
    expect(sacrament[:changes].map { it.values_at(:record, :action) }).to eq(
      [%w[meeting create], %w[talk create], %w[talk create], %w[song create], %w[song create], %w[song create]]
    )
    expect(sacrament[:changes][1..2]).to eq([
                                              { action: "create", record: "talk", before: nil, member_match: "one",
                                                after: { position: 1, speaker: "Bartell, Randal", purpose: "Youth Speaker", topic: "Faith" } },
                                              { action: "create", record: "talk", before: nil, member_match: "none",
                                                after: { position: 2, speaker: "Doe, Jane", purpose: nil, topic: nil } },
                                            ])
    expect(sacrament[:changes][3..].map { it.slice(:after, :hymn_match) }).to contain_exactly(
      { after: { song_type: "opening_hymn", title: "How Firm a Foundation #85" }, hymn_match: "one" },
      { after: { song_type: "sacrament_hymn", title: "How Firm a Foundation #85" }, hymn_match: "one" },
      { after: { song_type: "musical_number", title: "An Arrangement" } }
    )
  end

  context "when committing" do
    let(:dry_run) { false }

    it "saves every meeting with its talks and songs, unassigned, and logs each record" do
      allow(::Rails.logger).to receive(:info).and_call_original

      expect { import }.to change(::Meeting, :count).by(2).and change(::Talk, :count).by(2)
                                                                                     .and change(::Song, :count).by(3)

      meeting = unit.meetings.find_by!(date: Date.new(2026, 5, 10))
      expect(meeting).to have_attributes(meeting_type: "sacrament_meeting", scheduler: nil)
      expect(meeting.talks.map { [it.position, it.speaker_name, it.member] })
        .to eq([[1, "Bartell, Randal", members(:bartell_randal)], [2, "Doe, Jane", nil]])
      expect(::Rails.logger).to have_received(:info).with(/\A\[write\] via=mcp .* action=create /).exactly(7).times
    end

    it "changes nothing when the same batch is imported again" do
      import
      result = nil

      expect { result = import }.not_to(change { [::Meeting.count, ::Talk.count, ::Song.count] })
      expect(result.body[:meetings]).to eq([])
      expect(result.body[:skipped]).to eq([{ date: Date.new(2026, 5, 3), meeting_type: "testimony_meeting" },
                                           { date: Date.new(2026, 5, 10), meeting_type: "sacrament_meeting" }])
    end

    it "saves nothing when another request creates a meeting on one of the dates first" do
      allow_any_instance_of(::Meeting).to receive(:save!).and_raise(::ActiveRecord::RecordNotUnique) # rubocop:disable RSpec/AnyInstance

      result = nil
      expect { result = import }.not_to change(::Meeting, :count)
      expect(result.code).to eq(:conflict)
    end

    it "saves none of the meetings when one can't be imported" do
      result = nil
      expect { result = import([fast_sunday, sacrament_meeting.merge(talks: [{ speaker: " " }])]) }
        .not_to change(::Meeting, :count)

      expect(result.error).to eq("Nothing was imported, because 1 of the 2 meetings can't be. Meeting 2 " \
                                 "(2026-05-10): Talk 1 needs the speaker's name.")
      expect(result.details).to eq(meetings: [{ meeting: "meeting 2 (2026-05-10)",
                                                error: "Talk 1 needs the speaker's name." }])
    end
  end

  context "with contributors" do
    let(:fast_sunday) do
      { date: "2026-05-03", meeting_type: "testimony_meeting", conductor: " Bishop  Hill ",
        opening_prayer: "Doe, Jane", closing_prayer: "", organist: nil }
    end
    let(:dry_run) { false }

    it "previews and saves them, as Meetings::Update does, leaving blank ones empty" do
      changes = import([fast_sunday]).body[:meetings].sole[:changes]

      expect(changes.sole[:after][:contributors])
        .to eq(no_contributors.merge(conductor: "Bishop Hill", opening_prayer: "Doe, Jane"))
      expect(unit.meetings.find_by!(date: Date.new(2026, 5, 3)))
        .to have_attributes(conductor_name: "Bishop Hill", opening_prayer_name: "Doe, Jane", closing_prayer_name: nil,
                            presider_name: nil)
    end
  end

  it "refuses talks on a general conference, but takes one without talks" do
    conference = { date: "2026-04-05", meeting_type: "general_conference" }

    expect(import([conference])).not_to be_refused
    expect(import([conference.merge(talks: [{ speaker: "Doe, Jane" }])]).details[:meetings].sole[:error])
      .to eq("Ward members don't speak in general conference, so it can't have talks.")
  end

  it "skips a date the ward already has a meeting on, and builds the rest" do
    result = import([fast_sunday, { date: "2022-04-10", meeting_type: "testimony_meeting" }])

    expect(result.body[:meetings].pluck(:date)).to eq([Date.new(2026, 5, 3)])
    expect(result.body[:skipped]).to eq([{ date: Date.new(2022, 4, 10), meeting_type: "sacrament_meeting" }])
  end

  [nil, [], "2026-05-03", Array.new(27) { |i| { date: (Date.new(2026, 1, 4) + (i * 7)).iso8601 } }].each do |value|
    it "refuses #{value.inspect.truncate(40)} as the list of meetings" do
      expect(import(value).error).to eq("meetings must be a list of 1 to 26 meetings. Import a longer history in " \
                                        "several batches.")
    end
  end

  {
    "a meeting that isn't an object" => ["2026-05-03", "Each meeting must be an object with date and meeting_type."],
    "an unknown key" => [{ date: "2026-05-03", meeting_type: "testimony_meeting", unit_id: 2 },
                         "A meeting can't include unit_id. Use date, meeting_type, talks, songs, presider, " \
                         "conductor, chorister, organist, opening_prayer, closing_prayer."],
    "a contributor that isn't text" => [{ date: "2026-05-03", meeting_type: "testimony_meeting", organist: 5 },
                                        "organist must be a name, or null to leave it empty."],
    "a date that isn't real" => [{ date: "2026-02-30", meeting_type: "testimony_meeting" },
                                 "date must be a real date, as YYYY-MM-DD."],
    "a future date" => [{ date: "2026-06-21", meeting_type: "sacrament_meeting" },
                        "The date is in the future, and only past meetings can be imported."],
    "a missing meeting type" => [{ date: "2026-05-03" }, /\Ameeting_type must be one of sacrament_meeting, /],
    "talks that aren't a list" => [{ date: "2026-05-03", meeting_type: "sacrament_meeting", talks: "Doe, Jane" },
                                   "talks must be a list of talks, in program order."],
    "a talk that isn't an object" => [{ date: "2026-05-03", meeting_type: "sacrament_meeting", talks: ["Doe, Jane"] },
                                      "Talk 1 must be an object with the speaker's name."],
    "a talk's unknown key" => [{ date: "2026-05-03", meeting_type: "sacrament_meeting",
                                 talks: [{ speaker: "Doe, Jane", member_id: 1 }] },
                               "Talk 1 can't include member_id. Use speaker, topic, purpose."],
    "a speaker named twice" => [{ date: "2026-05-03", meeting_type: "sacrament_meeting",
                                  talks: [{ speaker: "Doe, Jane" }, { speaker: "doe,  jane" }] },
                                "Talk 2 repeats doe, jane, who already speaks in this meeting."],
    "a topic that isn't text" => [{ date: "2026-05-03", meeting_type: "sacrament_meeting",
                                    talks: [{ speaker: "Doe, Jane", topic: 5 }] },
                                  "Talk 1 topic must be text, or null to leave it empty."],
    "a song that isn't a hymn" => [{ date: "2026-05-03", meeting_type: "sacrament_meeting",
                                     songs: { opening_hymn: 99_999 } },
                                   "opening_hymn: 99999 isn't a hymn number. Give the song's title instead."],
  }.each do |description, (meeting, message)|
    it "refuses #{description}" do
      result = import([meeting])
      expect(result.code).to eq(:invalid_request)
      expect(result.details[:meetings].sole[:error]).to match(message)
    end
  end

  it "refuses two meetings on one date, naming both" do
    result = import([fast_sunday, fast_sunday.merge(meeting_type: "sacrament_meeting")])
    expect(result.details[:meetings].pluck(:meeting)).to eq(["meeting 1 (2026-05-03)", "meeting 2 (2026-05-03)"])
  end
end
