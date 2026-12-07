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
end
