require "rails_helper"

RSpec.describe Units::SetupStatus do
  subject(:status) { described_class.new(user: user).call }

  let(:user) { users(:sunny_bishopric).tap { it.update!(unit: unit) } }

  context "with a ward new to Edify" do
    let(:unit) { Unit.create!(name: "Brand New Ward") }

    it "reports nothing yet" do
      expect(status).to eq(
        members: { count: 0, last_imported_on: nil, possible_duplicates: 0 },
        meetings: { count: 0, first_date: nil, last_date: nil, past_without_talks: 0, past_without_songs: 0,
                    future: 0 },
        unmatched_speakers: 0
      )
    end
  end

  context "with a ward entering its meetings" do
    let(:unit) { Unit.create!(name: "Brand New Ward") }

    around { |example| travel_to(Date.new(2026, 6, 1)) { example.run } }

    before do
      meeting = ->(date, type) { unit.meetings.create!(date: date, meeting_type: type) }
      meeting.call(Date.new(2026, 5, 3), :testimony_meeting)
      meeting.call(Date.new(2026, 5, 10), :stake_conference)
      meeting.call(Date.new(2026, 5, 17), :sacrament_meeting).talks.create!(speaker_name: "Zz, Visitor")
      meeting.call(Date.new(2026, 5, 24), :sacrament_meeting).songs.create!(song_type: :opening_hymn, title: "Abide")
      meeting.call(Date.new(2026, 6, 1), :ward_conference)
      meeting.call(Date.new(2026, 6, 7), :sacrament_meeting)
    end

    it "counts the meetings, the gaps in past ones, and those still to come" do
      expect(status[:meetings]).to eq(
        count: 6, first_date: "2026-05-03", last_date: "2026-06-07",
        # The meetings of May 24 and today; a fast Sunday and a stake conference have no talks to plan.
        past_without_talks: 2,
        # Every past meeting but May 24's and the stake conference, which the stake plans.
        past_without_songs: 3,
        future: 1
      )
      expect(status[:unmatched_speakers]).to eq(1)
    end
  end

  context "with the members imported" do
    let(:unit) { units(:sunny_hills) }

    it "counts the members the leader sees, the last import and the possible duplicates" do
      expect { unit.members.create!(name: "Hill, Waylon James", gender: :male, birth_year: 1968) }
        .to change { described_class.new(user: user).call[:members][:possible_duplicates] }.by(1)
      expect(status[:members]).to include(count: unit.visible_members_for(user).count, last_imported_on: "2022-05-21")
    end

    it "counts the members the leader hides, for a leader who shows them" do
      user.update!(hide_moved_members: false)
      expect(status[:members][:count]).to eq(unit.members.count)
    end
  end
end
