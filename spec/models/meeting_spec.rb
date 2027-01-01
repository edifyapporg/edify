require "rails_helper"

describe ::Meeting do
  subject { described_class.new(date: date) }

  describe "#status for meetings with no talks" do
    let(:meeting) { meetings(:meeting_6) }

    before { meeting.update!(meeting_type: meeting_type) }

    context "when it is a sacrament meeting" do
      let(:meeting_type) { :sacrament_meeting }
      it { expect(meeting.status).to eq(:empty) }
    end

    context "when it is a ward conference, which has speakers like a sacrament meeting" do
      let(:meeting_type) { :ward_conference }
      it { expect(meeting.status).to eq(:empty) }
    end

    context "when it is a meeting without assigned speakers" do
      let(:meeting_type) { :testimony_meeting }
      it { expect(meeting.status).to eq(:ok) }
    end
  end

  describe "becoming a general conference" do
    let(:meeting) { units(:sunny_hills).meetings.create!(date: "2030-01-06", meeting_type: :sacrament_meeting) }

    it "is allowed without talks" do
      expect(meeting.update(meeting_type: :general_conference)).to be(true)
    end

    it "is refused while the meeting has talks" do
      meeting.talks.create!(speaker_name: "Lee, Ann")

      expect(meeting.update(meeting_type: :general_conference)).to be(false)
      expect(meeting.errors.full_messages.sole).to start_with("This meeting has talks, and ward members don't speak")
    end

    it "leaves one that already has talks free to change in other ways" do
      meeting.talks.create!(speaker_name: "Lee, Ann")
      meeting.update_columns(meeting_type: :general_conference)

      expect(meeting.reload.update(date: "2030-01-13")).to be(true)
      expect(meeting.update(meeting_type: :sacrament_meeting)).to be(true)
    end
  end

  describe "#songs" do
    let(:meeting) { units(:sunny_hills).meetings.create!(date: "2030-01-06", meeting_type: :sacrament_meeting) }

    before do
      %w[closing_hymn prelude opening_hymn prelude].each_with_index do |song_type, i|
        meeting.songs.create!(song_type: song_type, title: "Song #{i}")
      end
    end

    it "loads in program order, prelude first, then in the order added within a type" do
      expect(meeting.songs.reload.map(&:title)).to eq(["Song 1", "Song 3", "Song 2", "Song 0"])
    end

    it "keeps that order when preloaded" do
      expect(described_class.includes(:songs).find(meeting.id).songs.map(&:title)).to eq(["Song 1", "Song 3", "Song 2", "Song 0"])
    end
  end

  describe "#not_yet_occurred?" do
    let(:result) { subject.not_yet_occurred? }

    context "when the meeting is in the past" do
      let(:date) { 3.days.ago }
      it { expect(result).to eq(false) }
    end

    context "when the meeting is on the current date" do
      let(:date) { Date.current }
      it { expect(result).to eq(true) }
    end

    context "when the meeting is in the future" do
      let(:date) { 3.days.from_now }
      it { expect(result).to eq(true) }
    end
  end

  describe "#needs_scheduler?" do
    let(:meeting) do
      units(:sunny_hills).meetings.create!(date: date, meeting_type: meeting_type, scheduler: scheduler)
    end
    let(:date) { 3.days.from_now.to_date }
    let(:meeting_type) { :sacrament_meeting }
    let(:scheduler) { nil }
    let(:result) { meeting.needs_scheduler? }

    context "when a coming sacrament meeting short of speakers has no scheduler" do
      it { expect(result).to eq(true) }
    end

    context "when a coming ward conference short of speakers has no scheduler" do
      let(:meeting_type) { :ward_conference }
      it { expect(result).to eq(true) }
    end

    context "when the meeting has a scheduler" do
      let(:scheduler) { users(:sunny_bishopric) }
      it { expect(result).to eq(false) }
    end

    context "when the meeting has already happened" do
      let(:date) { 3.days.ago.to_date }
      it { expect(result).to eq(false) }
    end

    context "when the meeting is a type that takes no talks" do
      let(:meeting_type) { :stake_conference }
      it { expect(result).to eq(false) }
    end

    context "when the meeting is fully scheduled" do
      before do
        Meeting::MINIMUM_SPEAKERS.times { |i| meeting.talks.create!(speaker_name: "Example, Speaker #{i}") }
      end

      it { expect(result).to eq(false) }
    end
  end

  describe "#status" do
    let(:meeting) { meetings(:meeting_2) }
    let(:result) { meeting.status }

    before { meeting.talks.where(position: (talk_count + 1)..).delete_all }

    context "when a sacrament meeting has no talks" do
      let(:talk_count) { 0 }
      it { expect(result).to eq(:empty) }
    end

    context "when a sacrament meeting has fewer talks than the minimum" do
      let(:talk_count) { Meeting::MINIMUM_SPEAKERS - 1 }
      it { expect(result).to eq(:incomplete) }
    end

    context "when a sacrament meeting has exactly the minimum number of talks" do
      let(:talk_count) { Meeting::MINIMUM_SPEAKERS }
      it { expect(result).to eq(:ok) }
    end

    context "when a sacrament meeting has more talks than the minimum" do
      let(:talk_count) { 3 }
      it { expect(result).to eq(:ok) }
    end
  end

  describe "progress" do
    let(:meeting) do
      units(:sunny_hills).meetings.create!(date: date, meeting_type: meeting_type, scheduler: scheduler)
    end
    let(:date) { 3.days.from_now.to_date }
    let(:meeting_type) { :sacrament_meeting }
    let(:scheduler) { nil }

    def add_talks(count)
      count.times { |i| meeting.talks.create!(speaker_name: "Example, Speaker #{i}") }
    end

    describe "#scheduler_progress" do
      let(:result) { meeting.scheduler_progress }

      context "when the meeting has a scheduler" do
        let(:scheduler) { users(:sunny_bishopric) }
        it { expect(result).to be_done }
      end

      context "when the meeting needs a scheduler and has none" do
        it { expect(result).to be_needs_attention }
        it { expect(result.fraction).to be_nil }
      end

      context "when the meeting is fully scheduled without a scheduler" do
        before { add_talks(Meeting::MINIMUM_SPEAKERS) }

        it { expect(result).to be_nil }
      end

      context "when a meeting with no scheduler has already happened" do
        let(:date) { 3.days.ago.to_date }
        it { expect(result).to be_nil }
      end

      context "when the meeting is a testimony meeting with no scheduler" do
        let(:meeting_type) { :testimony_meeting }
        it { expect(result).to be_nil }
      end

      context "when the stake plans the meeting, even with a scheduler" do
        let(:meeting_type) { :stake_conference }
        let(:scheduler) { users(:sunny_bishopric) }
        it { expect(result).to be_nil }
      end
    end

    describe "#talks_progress" do
      let(:result) { meeting.talks_progress }

      context "when a sacrament meeting is short of speakers" do
        before { add_talks(Meeting::MINIMUM_SPEAKERS - 1) }

        it "needs attention and counts the speakers against the minimum" do
          expect(result).to be_needs_attention
          expect(result.fraction).to eq("#{Meeting::MINIMUM_SPEAKERS - 1}/#{Meeting::MINIMUM_SPEAKERS}")
        end
      end

      context "when a sacrament meeting has more speakers than the minimum" do
        before { add_talks(Meeting::MINIMUM_SPEAKERS + 1) }

        it { expect(result).to be_done }
      end

      context "when a ward conference has no speakers" do
        let(:meeting_type) { :ward_conference }
        it { expect(result.fraction).to eq("0/#{Meeting::MINIMUM_SPEAKERS}") }
      end

      %i[testimony_meeting primary_program musical_testimony].each do |type|
        context "when the meeting is a #{type}, which takes no talks" do
          let(:meeting_type) { type }
          it { expect(result).to be_not_applicable }
        end
      end

      context "when the meeting has already happened" do
        let(:date) { 3.days.ago.to_date }
        it { expect(result).to be_needs_attention }
      end
    end

    describe "#music_progress" do
      let(:result) { meeting.music_progress }

      context "when the meeting has no songs" do
        it { expect(result.fraction).to eq("0/3") }
      end

      context "when the meeting has an opening and closing hymn and optional songs, but no sacrament hymn" do
        before do
          %w[prelude opening_hymn musical_number congregational_hymn closing_hymn postlude].each do |song_type|
            meeting.songs.create!(song_type: song_type, title: "Example #{song_type}")
          end
        end

        it "needs attention and counts only the required hymns" do
          expect(result).to be_needs_attention
          expect(result.fraction).to eq("2/3")
        end
      end

      context "when the meeting has the opening, sacrament and closing hymns" do
        before do
          Meeting::REQUIRED_SONG_TYPES.each do |song_type|
            meeting.songs.create!(song_type: song_type, title: "Example #{song_type}")
          end
        end

        it { expect(result).to be_done }
      end

      context "when the meeting is a testimony meeting" do
        let(:meeting_type) { :testimony_meeting }
        it { expect(result).to be_needs_attention }
      end
    end

    describe "#contributors_progress" do
      let(:result) { meeting.contributors_progress }

      context "when four of the six roles are filled" do
        before do
          meeting.update!(Meeting::CONTRIBUTOR_TITLES.keys.first(4).index_with { "Example Name" })
        end

        it "needs attention and counts the filled roles" do
          expect(result).to be_needs_attention
          expect(result.fraction).to eq("4/6")
        end
      end

      context "when all six roles are filled" do
        before { meeting.update!(Meeting::CONTRIBUTOR_TITLES.keys.index_with { "Example Name" }) }

        it { expect(result).to be_done }
      end
    end

    %i[stake_conference general_conference].each do |type|
      context "when the meeting is a #{type}, which the ward doesn't plan" do
        let(:meeting_type) { type }

        it "has no talks, music or contributors progress" do
          expect(meeting.talks_progress).to be_nil
          expect(meeting.music_progress).to be_nil
          expect(meeting.contributors_progress).to be_nil
        end
      end
    end

    describe "#still_to_plan?" do
      let(:result) { meeting.still_to_plan? }

      context "when the ward plans a coming meeting" do
        let(:meeting_type) { :testimony_meeting }
        it { expect(result).to eq(true) }
      end

      context "when the meeting has already happened" do
        let(:date) { 3.days.ago.to_date }
        it { expect(result).to eq(false) }
      end

      context "when the stake plans the meeting" do
        let(:meeting_type) { :stake_conference }
        it { expect(result).to eq(false) }
      end
    end
  end

  describe "#previous_meeting and #next_meeting" do
    let(:unit) { units(:sunny_hills) }
    # Later than any fixture, so the meetings either side are the ones made here.
    let!(:first) { unit.meetings.create!(date: Date.new(2040, 3, 4), meeting_type: :sacrament_meeting) }
    let!(:middle) { unit.meetings.create!(date: Date.new(2040, 3, 11), meeting_type: :stake_conference) }
    let!(:last) { unit.meetings.create!(date: Date.new(2040, 3, 18), meeting_type: :sacrament_meeting) }

    before { units(:pleasant_forest).meetings.create!(date: Date.new(2040, 3, 14), meeting_type: :sacrament_meeting) }

    it "finds the unit's meetings either side by date, whatever their type" do
      expect(middle.previous_meeting).to eq(first)
      expect(middle.next_meeting).to eq(last)
    end

    it "ignores other units' meetings" do
      expect(last.previous_meeting).to eq(middle)
    end

    it "is nil past the unit's last meeting" do
      expect(last.next_meeting).to be_nil
    end
  end

  describe ".occurring_between" do
    let(:unit) { units(:sunny_hills) }

    it "includes meetings on both end dates and none outside them" do
      dates = %w[2026-10-31 2026-11-01 2026-11-15 2026-11-29 2026-11-30].map { |d| Date.iso8601(d) }
      dates.each { |d| unit.meetings.create!(date: d, meeting_type: :sacrament_meeting) }

      found = unit.meetings.occurring_between(Date.new(2026, 11, 1), Date.new(2026, 11, 29)).pluck(:date)

      expect(found).to contain_exactly(Date.new(2026, 11, 1), Date.new(2026, 11, 15), Date.new(2026, 11, 29))
    end
  end

  describe "#destroy" do
    it "refuses while the meeting has talks, so the talks keep their date and ward" do
      meeting = meetings(:meeting_2)

      expect(meeting.destroy).to be(false)
      expect(meeting.errors.full_messages)
        .to contain_exactly("This meeting has talks. Delete them before deleting the meeting.")
      expect(described_class.exists?(meeting.id)).to be(true)
    end

    it "destroys a meeting without talks, along with its songs" do
      meeting = meetings(:meeting_1)

      expect { meeting.destroy }.to change(Song, :count).by(-meeting.songs.count)
      expect(described_class.exists?(meeting.id)).to be(false)
    end
  end

  describe "its history" do
    let(:meeting) do
      units(:sunny_hills).meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting,
                                           organist_name: "Lee, Ann")
    end

    it "keeps the old and new value of each detail changed" do
      meeting.update!(organist_name: "Park, Joy", presider_name: "Smith, John")

      expect(meeting.versions.last.event).to eq("update")
      expect(meeting.versions.last.object_changes.except("updated_at"))
        .to eq("organist_name" => ["Lee, Ann", "Park, Joy"], "presider_name" => [nil, "Smith, John"])
    end

    it "records a move to another ward" do
      other = units(:pleasant_forest)

      expect { meeting.update!(unit: other) }.to change { meeting.versions.count }.by(1)
      expect(meeting.versions.last.object_changes).to include("unit_id" => [units(:sunny_hills).id, other.id])
    end

    it "records nothing when a talk or song changes" do
      meeting

      expect do
        meeting.talks.create!(speaker_name: "Jones, Sam")
        meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")
      end.not_to(change { meeting.versions.count })
    end

    it "outlives the meeting" do
      meeting.destroy!

      history = PaperTrail::Version.where(item_type: "Meeting", item_id: meeting.id).order(:id)
      expect(history.map(&:event)).to eq(%w[create destroy])
      expect(history.last.object).to include("date" => "2027-01-31", "organist_name" => "Lee, Ann")
    end
  end

  describe "#contributors_changed_at" do
    let(:meeting) { units(:sunny_hills).meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }

    it "gives the latest time each contributor changed in the last minute, and leaves out the rest" do
      meeting.update!(organist_name: "Lee, Ann")
      travel 2.minutes
      meeting.update!(presider_name: "Smith, John", chorister_name: "Park, Joy")
      travel 5.seconds
      meeting.update!(presider_name: "Jones, Sam", meeting_type: :testimony_meeting)

      times = meeting.contributors_changed_at
      expect(times.keys).to contain_exactly(:presider_name, :chorister_name)
      expect(times[:presider_name]).to eq(meeting.updated_at)
      expect(times[:chorister_name]).to be < times[:presider_name]
    end
  end
end
