require "rails_helper"

describe ::Unit do
  describe ".find_by_typed_name" do
    let(:unit) { units(:sunny_hills) }

    ["Sunny Hills 3rd Ward", "sunny hills 3rd ward", "  Sunny  Hills 3rd Ward "].each do |typed|
      it "finds the ward by #{typed.inspect}" do
        expect(described_class.find_by_typed_name(typed)).to eq(unit)
      end
    end

    it "finds a ward whose own name has extra spaces" do
      unit.update_column(:name, " Sunny  Hills 3rd Ward ")
      expect(described_class.find_by_typed_name("Sunny Hills 3rd Ward")).to eq(unit)
    end

    it "prefers the exact name, then the oldest ward" do
      exact = described_class.create!(name: "SUNNY HILLS 3RD WARD")
      expect(described_class.find_by_typed_name("SUNNY HILLS 3RD WARD")).to eq(exact)
      expect(described_class.find_by_typed_name("sunny hills 3rd ward")).to eq(unit)
    end

    [nil, "", "Sunny Hills", "Sunny Hills 3rd War%"].each do |typed|
      it "finds nothing for #{typed.inspect}" do
        expect(described_class.find_by_typed_name(typed)).to be_nil
      end
    end
  end

  describe "#next_available_sunday" do
    let(:unit) { units(:sunny_hills) }

    let(:result) { unit.next_available_sunday }
    before { travel_to(test_date) }

    context "when the upcoming Sunday does not have a meeting scheduled" do
      let(:test_date) { "2022-05-02" }

      it "returns the upcoming Sunday" do
        expect(result).to eq("2022-05-08".to_date)
      end

      context "when there is a meeting scheduled on the upcoming Saturday" do
        before { unit.meetings.create!(date: "2022-05-07", meeting_type: :stake_conference) }

        it "returns the upcoming Sunday" do
          expect(result).to eq("2022-05-08".to_date)
        end
      end
    end

    context "when the upcoming Sunday has a meeting scheduled but the next does not" do
      let(:test_date) { "2022-04-30" }

      it "returns the first available Sunday" do
        expect(result).to eq("2022-05-08".to_date)
      end
    end

    context "when several upcoming Sundays have meetings scheduled" do
      let(:test_date) { "2022-03-25" }

      it "returns the first available Sunday" do
        expect(result).to eq("2022-05-08".to_date)
      end
    end

    context "when there are no meetings scheduled in the future" do
      let(:test_date) { "2022-05-16" }

      it "returns the first available Sunday" do
        expect(result).to eq("2022-05-22".to_date)
      end
    end
  end

  describe "#song_last_sung" do
    let(:unit) { units(:sunny_hills) }
    let(:result) { unit.song_last_sung(title, date) }
    let(:title) { "Away in a Manger #206" }
    let(:date) { "2022-04-10".to_date }

    context "when the song was sung previously" do
      context "when sung as an opening song" do
        it { expect(result).to eq(songs(:song_1)) }
      end

      context "when played as a prelude song" do
        before { songs(:song_1).update(song_type: :prelude) }

        it { expect(result).to be_nil }
      end
    end

    context "when the song was sung more than once, as different types" do
      let(:title) { "Hymn Sung Twice" }

      before do
        [["2022-01-02", :opening_hymn], ["2022-02-06", :closing_hymn]].each do |meeting_date, song_type|
          unit.meetings.create!(date: meeting_date, meeting_type: :sacrament_meeting)
              .songs.create!(song_type: song_type, title: title)
        end
      end

      it "finds the most recent, not the one earliest in the program" do
        expect(result.meeting.date).to eq("2022-02-06".to_date)
      end
    end

    context "when the song was sung after but not previously" do
      let(:date) { "2022-03-03".to_date }
      it { expect(result).to be_nil }
    end

    context "when the song was never sung" do
      let(:title) { "Not a real song" }
      it { expect(result).to be_nil }
    end

    context "when title is blank" do
      let(:title) { "" }
      it { expect(result).to be_nil }
    end

    context "when title is nil" do
      let(:title) { nil }
      it { expect(result).to be_nil }
    end

    context "when date is nil" do
      let(:date) { nil }
      it { expect(result).to be_nil }
    end
  end

  describe "#speaker_last_talk" do
    let(:unit) { units(:sunny_hills) }
    let(:result) { unit.speaker_last_talk(name, date) }
    let(:name) { "Hill, Waylon" }
    let(:date) { "2022-04-17".to_date }

    context "when the speaker spoke previously" do
      it { expect(result).to eq(talks(:talk_2)) }
    end

    context "when the speaker spoke after but not previously" do
      let(:date) { "2022-03-03".to_date }
      it { expect(result).to be_nil }
    end

    context "when the speaker never spoke" do
      let(:name) { "Not a real speaker" }
      it { expect(result).to be_nil }
    end

    context "when name is blank" do
      let(:name) { "" }
      it { expect(result).to be_nil }
    end

    context "when name is nil" do
      let(:name) { nil }
      it { expect(result).to be_nil }
    end

    context "when date is nil" do
      let(:date) { nil }
      it { expect(result).to be_nil }
    end
  end

  describe "#history" do
    let(:unit) { units(:sunny_hills) }
    let(:meeting) { unit.meetings.create!(date: "2030-01-06", meeting_type: :sacrament_meeting) }
    let(:summary) { unit.history.order(:id).map { [it.item_type, it.event] } }

    before { PaperTrail::Version.delete_all }

    it "holds the changes to the ward's meetings, talks and songs, even once they are deleted" do
      talk = meeting.talks.create!(speaker_name: "Lee, Ann")
      meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")
      talk.destroy!
      meeting.reload.destroy!

      expect(summary).to contain_exactly(%w[Meeting create], %w[Talk create], %w[Song create], %w[Talk destroy],
                                         %w[Song destroy], %w[Meeting destroy])
    end

    it "holds a change to a talk of a meeting older than the history" do
      meeting
      PaperTrail::Version.delete_all
      meeting.talks.create!(speaker_name: "Lee, Ann")

      expect(summary).to eq([%w[Talk create]])
    end

    it "leaves out other wards" do
      other = units(:pleasant_forest).meetings.create!(date: "2030-01-06", meeting_type: :sacrament_meeting)
      other.talks.create!(speaker_name: "Lee, Ann")
      other.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")

      expect(summary).to be_empty
    end
  end
end
