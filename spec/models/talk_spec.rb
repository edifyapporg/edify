require "rails_helper"

RSpec.describe ::Talk do
  let(:meeting) { units(:sunny_hills).meetings.create!(date: Date.new(2026, 11, 8), meeting_type: :sacrament_meeting) }
  let!(:jane) { meeting.talks.create!(speaker_name: "Smith, Jane", purpose: "Departing Missionary") }
  let!(:john) { meeting.talks.create!(speaker_name: "Smithson, John", purpose: "Stake Representative") }
  let!(:odd) { meeting.talks.create!(speaker_name: "Odd_Name 100%", purpose: nil) }

  def speakers(relation)
    relation.where(id: [jane, john, odd].map(&:id)).pluck(:speaker_name)
  end

  describe ".speaker_matching" do
    it "matches every word of the speaker's name, in any order, ignoring case" do
      expect(speakers(described_class.speaker_matching("jane SMITH"))).to eq(["Smith, Jane"])
      expect(speakers(described_class.speaker_matching("smith"))).to contain_exactly("Smith, Jane", "Smithson, John")
    end

    it "treats LIKE wildcards as plain characters" do
      expect(speakers(described_class.speaker_matching("_"))).to eq(["Odd_Name 100%"])
      expect(speakers(described_class.speaker_matching("%"))).to eq(["Odd_Name 100%"])
    end
  end

  describe ".purpose_containing" do
    it "matches part of the purpose, ignoring case" do
      expect(speakers(described_class.purpose_containing("missionary"))).to eq(["Smith, Jane"])
      expect(speakers(described_class.purpose_containing("  stake  "))).to eq(["Smithson, John"])
    end

    it "never matches a talk without a purpose" do
      expect(speakers(described_class.purpose_containing("a"))).not_to include("Odd_Name 100%")
    end
  end

  describe ".sort_by_meeting_date_desc and .sort_by_meeting_date_asc" do
    let(:earlier) { units(:sunny_hills).meetings.create!(date: Date.new(2026, 11, 1), meeting_type: :sacrament_meeting) }
    let!(:earlier_talk) { earlier.talks.create!(speaker_name: "Earlier, Ed") }

    # Moving Odd to the top makes the program order differ from the order the talks were created in.
    before { odd.insert_at(1) }

    def sorted(scope)
      described_class.where(id: [jane, john, odd, earlier_talk].map(&:id)).unscope(:order).public_send(scope)
                     .pluck(:speaker_name)
    end

    it "lists a Sunday's talks in program order, whichever way the dates run" do
      expect(sorted(:sort_by_meeting_date_desc)).to eq(["Odd_Name 100%", "Smith, Jane", "Smithson, John", "Earlier, Ed"])
      expect(sorted(:sort_by_meeting_date_asc)).to eq(["Earlier, Ed", "Odd_Name 100%", "Smith, Jane", "Smithson, John"])
    end
  end

  describe "#insert_at" do
    let(:program) { units(:sunny_hills).meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting) }
    let!(:talks) { %w[Alpha Bravo Charlie].map { program.talks.create!(speaker_name: it) } }

    # The positions pass through a duplicate while acts_as_list shifts them, which the deferred
    # unique_meeting_id_position constraint allows until the transaction commits.
    it "moves a talk earlier, as dragging it on the meeting page does" do
      talks.last.insert_at(1)
      expect(program.talks.reload.map(&:speaker_name)).to eq(%w[Charlie Alpha Bravo])
    end

    it "moves a talk later" do
      talks.first.insert_at(3)
      expect(program.talks.reload.map(&:speaker_name)).to eq(%w[Bravo Charlie Alpha])
    end
  end

  describe "on a general conference" do
    let(:conference) do
      units(:sunny_hills).meetings.create!(date: Date.new(2027, 4, 4), meeting_type: :general_conference)
    end
    let(:message) { "Ward members don't speak in general conference, so it can't have talks." }

    it "can't be added or moved there" do
      expect(conference.talks.build(speaker_name: "Lee, Ann").tap(&:valid?).errors.full_messages).to eq([message])
      expect(jane.update(meeting: conference)).to be(false)
      expect(jane.errors.full_messages).to eq([message])
    end

    it "can be changed, moved off or deleted when it is already there" do
      [jane, john].each { it.update_columns(meeting_id: conference.id) }

      expect(jane.reload.update(topic: "Faith")).to be(true)
      expect(jane.update(meeting: meeting)).to be(true)
      expect(john.reload.destroy).to be_truthy
    end

    it "can be added to every other type of meeting" do
      (Meeting.meeting_types.keys - ["general_conference"]).each do |type|
        meeting.update!(meeting_type: type)
        expect(meeting.talks.build(speaker_name: "Lee, Ann")).to be_valid
      end
    end
  end

  describe "linking to a member" do
    let(:unit) { units(:sunny_hills) }

    def namesake(born, synced_on: unit.last_synced_on)
      unit.members.create!(name: "Zz, Pat", gender: :female, birth_year: born, synced_on: synced_on)
    end

    def talk = meeting.talks.create!(speaker_name: "Zz, Pat")

    it "links the one member of the speaker's name" do
      pat = namesake(1980)
      expect(talk.member).to eq(pat)
    end

    it "links no one when two members in the ward share the name" do
      namesake(1980)
      namesake(1990)
      expect(talk.member).to be_nil
    end

    it "links the namesake still in the ward when the other has moved out" do
      namesake(1980, synced_on: unit.last_synced_on - 1.month)
      current = namesake(1990)
      expect(talk.member).to eq(current)
    end
  end

  describe "its history" do
    it "keeps the old and new value of each detail changed" do
      jane.update!(topic: "Hope")
      expect(jane.versions.last.object_changes.except("updated_at")).to eq("topic" => [nil, "Hope"])
    end

    it "records the talk moved, and not those that shift to make room" do
      PaperTrail::Version.delete_all

      odd.insert_at(1)

      expect(PaperTrail::Version.distinct.pluck(:item_type, :item_id)).to eq([["Talk", odd.id]])
      expect([jane, john, odd].map { it.reload.position }).to eq([2, 3, 1])
    end
  end
end
