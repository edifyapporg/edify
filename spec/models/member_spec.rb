require "rails_helper"

describe ::Member do
  let(:member) { members(:bartell_randal) }

  describe "#age_this_year" do
    before { travel_to "2022-04-15" }

    it "returns the age the member turns this calendar year" do
      expect(member.age_this_year).to eq(25)
    end
  end

  describe "#bio" do
    before { travel_to "2022-04-15" }

    it "returns the gender and the age the member turns this year" do
      expect(member.bio).to eq("Male, turns 25 this year")
    end

    it "returns only the gender when the birth year is unknown" do
      member.birth_year = nil
      expect(member.bio).to eq("Male")
    end
  end

  describe "birthdate" do
    let(:unit) { units(:sunny_hills) }

    it "keeps only the year of a full birthdate" do
      created = unit.members.create!(name: "Year, Only", gender: :female, birthdate: "12 Mar 1991")

      expect(created.reload.birth_year).to eq(1991)
      expect(created.birthdate).to be_nil
    end

    it "leaves the birth year alone when a blank birthdate is given" do
      member.update!(birthdate: "")
      expect(member.reload.birth_year).to eq(1997)
    end

    it "checks the minimum speaker age against the exact date" do
      eight_tomorrow = (described_class::MINIMUM_SPEAKER_AGE.years.ago + 1.day).to_date
      young = unit.members.new(name: "Young, Not Yet", gender: :male, birthdate: eight_tomorrow)

      expect(young).not_to be_valid
      expect(young.errors.full_messages).to include("Birthdate member is not old enough")
    end

    it "checks the minimum speaker age by year when only a birth year is given" do
      turns_eight = unit.members.new(name: "Year, Eight", gender: :male, birth_year: Date.current.year - 8)
      turns_seven = unit.members.new(name: "Year, Seven", gender: :male, birth_year: Date.current.year - 7)

      expect(turns_eight).to be_valid
      expect(turns_seven).not_to be_valid
      expect(turns_seven.errors.full_messages).to include("Birth year member is not old enough")
    end

    it "refuses a birth year before 1900, in the future, or not a whole number" do
      [1899, Date.current.year + 1, "1990.5"].each do |year|
        expect(unit.members.new(name: "Odd, Year", gender: :male, birth_year: year)).not_to be_valid
      end
    end

    it "allows the same name and birth year in different units, but not in one" do
      other_unit = units.find { it != member.unit }

      expect(other_unit.members.new(name: member.name, gender: :male, birth_year: 1997)).to be_valid
      expect(member.unit.members.new(name: member.name, gender: :male, birth_year: 1997)).not_to be_valid
    end
  end

  describe "#created_on_first_sync?" do
    let(:result) { member.created_on_first_sync? }
    let(:unit) { member.unit }

    context "when the member was created on the date of the first sync" do
      before { member.update(created_at: unit.first_synced_on) }

      it { expect(result).to eq(true) }

      context "when the member was created after the date of the first sync" do
        before { member.update(created_at: unit.first_synced_on + 30.days) }

        it { expect(result).to eq(false) }
      end
    end
  end

  describe "#last_talk_date" do
    let(:result) { member.last_talk_date }
    context "when the member has never given a talk" do
      let(:member) { members(:bartell_randal) }
      it "returns nil" do
        expect(result).to be_nil
      end
    end

    context "when the member has given a single talk" do
      let(:member) { members(:barrows_kenneth) }
      it "returns the talk date" do
        expect(result).to eq("2022-04-10".to_date)
      end
    end

    context "when the member has given multiple talks" do
      let(:member) { members(:hill_waylon) }
      it "returns the most recent talk date" do
        expect(result).to eq("2022-04-10".to_date)
      end
    end
  end

  describe "sorting by last talk" do
    subject(:sorted_names) do
      sorted = described_class.where(id: members_in_sort.map(&:id))
                              .with_last_talk_date
                              .ransack(s: described_class::LAST_TALK_SORTS)
      sorted.result.map(&:name)
    end

    let(:members_in_sort) do
      [paused, recent_speaker, older_speaker, tied_speaker, oldest_speaker, expired_pause, never_spoken]
    end
    let(:never_spoken) { members(:bartell_randal) }
    let(:expired_pause) { members(:predovic_mohamed) }
    let(:oldest_speaker) { members(:barrows_kenneth) } # spoke 2022-04-10
    let(:tied_speaker) { members(:hill_waylon) } # last spoke 2022-04-10, after an earlier talk
    let(:older_speaker) { members(:nikolaus_jetta) } # spoke 2022-04-17
    let(:recent_speaker) { members(:waelchi_lindsey) }
    let(:paused) { members(:zboncak_ivy) }

    before do
      travel_to("2022-05-20")
      meetings(:meeting_6).talks.create!(speaker_name: recent_speaker.name) # 2022-05-15
      expired_pause.update!(paused_until: "2022-05-01")
      paused.update!(paused_until: "2022-06-01")
    end

    it "puts those who have never spoken first, then the longest ago, with current pauses last" do
      expect(sorted_names).to eq(
        [never_spoken, expired_pause, oldest_speaker, tied_speaker, older_speaker, recent_speaker, paused].map(&:name),
      )
    end
  end

  describe "#new_member?" do
    let(:result) { member.new_member? }
    let(:unit) { member.unit }

    context "when the member was created on the date of the first sync" do
      before { member.update(created_at: unit.first_synced_on) }

      it { expect(result).to eq(false) }
    end

    context "when the member was created after the date of the first sync" do
      before { member.update(created_at: unit.first_synced_on + 10.days) }

      context "when a short time has passed" do
        before { travel_to("2022-05-15") }

        it { expect(result).to eq(true) }
      end

      context "when a long time has passed" do
        before { travel_to("2023-05-15") }

        it { expect(result).to eq(false) }
      end
    end
  end

  describe ".newcomers" do
    subject(:newcomers) { unit.members.newcomers }

    let(:unit) { units(:sunny_hills) }
    let(:today) { Date.new(2024, 5, 15) }

    before do
      travel_to today
      unit.members.update_all(created_at: unit.first_synced_on)
      unit.update!(last_synced_on: today - 7)
    end

    def add(name, joined:, synced_on: unit.last_synced_on)
      unit.members.create!(name: name, gender: :female, birth_year: 1990, created_at: joined, synced_on: synced_on)
    end

    it "keeps only those who carry the New badge" do
      imported = add("Imported, Ida", joined: today - 30)
      by_hand = add("Byhand, Bea", joined: today - 1, synced_on: nil)
      almost_a_year = add("Almost, Ann", joined: today - 365)
      add("Year, Yara", joined: today - 366)
      add("Moved, Mona", joined: today - 30, synced_on: today - 14)
      spoke = add("Spoke, Sue", joined: today - 30)
      meetings(:meeting_6).talks.create!(speaker_name: spoke.name, member: spoke)

      expect(newcomers).to contain_exactly(imported, by_hand, almost_a_year)
      expect(newcomers).to match_array(unit.members.select(&:newcomer?))
    end

    it "leaves out those who were there for the first import" do
      unit.update!(first_synced_on: today - 30)
      add("First, Fay", joined: today - 30)

      expect(newcomers).to be_empty
      expect(unit.members.select(&:newcomer?)).to be_empty
    end

    it "counts members of a ward that has never imported" do
      unit.update!(first_synced_on: nil, last_synced_on: nil)
      by_hand = add("Byhand, Bea", joined: today - 1, synced_on: nil)

      expect(newcomers).to contain_exactly(by_hand)
      expect(unit.members.select(&:newcomer?)).to contain_exactly(by_hand)
    end
  end

  describe "#not_in_most_recent_sync?" do
    let(:result) { member.not_in_most_recent_sync? }
    let(:unit) { member.unit }

    before { unit.update(last_synced_on: "2022-04-15") }

    context "when the member was synced on the same day as the most recent unit sync" do
      before { member.update(synced_on: "2022-04-15") }

      it { expect(result).to eq(false) }
    end

    context "when the member was synced later than the most recent unit sync" do
      before { member.update(synced_on: "2022-04-20") }

      it { expect(result).to eq(false) }
    end

    context "when the member was synced earlier than the most recent unit sync" do
      before { member.update(synced_on: "2022-04-10") }

      it { expect(result).to eq(true) }
    end

    context "when the member was added by hand before the most recent unit sync" do
      before { member.update(synced_on: nil, created_at: member.unit.last_synced_on - 1) }

      it { expect(result).to eq(true) }
    end

    context "when the member was added by hand on the day of the most recent unit sync" do
      before { member.update(synced_on: nil, created_at: member.unit.last_synced_on) }

      it { expect(result).to eq(false) }
    end

    context "when the member was added by hand since the most recent unit sync" do
      before { member.update(synced_on: nil, created_at: member.unit.last_synced_on + 1) }

      it { expect(result).to eq(false) }
    end

    context "when the unit has never been imported" do
      before do
        unit.update(last_synced_on: nil)
        member.update(synced_on: "2022-04-10")
      end

      it { expect(result).to eq(false) }
    end
  end

  describe ".current_since" do
    subject(:filtered) { unit.members.current_since(unit.last_synced_on) }

    let(:unit) { units(:sunny_hills) }
    let(:current_member) { members(:bartell_randal) } # synced_on == unit.last_synced_on
    let(:moved_member) { members(:hill_waylon) } # synced_on before unit.last_synced_on
    let(:hand_added_member) { members(:user_unassigned) } # synced_on is nil

    it "keeps only members in the most recent import or added by hand since, as #not_in_most_recent_sync? has it" do
      hand_added_member.update!(created_at: unit.last_synced_on)

      expect(filtered).to include(current_member, hand_added_member)
      expect(filtered).not_to include(moved_member)
      expect(filtered).to match_array(unit.members.reject(&:not_in_most_recent_sync?))
    end

    it "drops a member added by hand whom a later import didn't include" do
      hand_added_member.update!(created_at: unit.last_synced_on - 1)

      expect(filtered).not_to include(hand_added_member)
      expect(filtered).to match_array(unit.members.reject(&:not_in_most_recent_sync?))
    end
  end

  describe "#paused?" do
    let(:result) { member.paused? }
    before { travel_to("2022-04-15") }

    context "when the member has no paused_until date" do
      before { member.update(paused_until: nil) }

      it { expect(result).to eq(false) }
    end

    context "when the member has a paused_until date that is before the current date" do
      before { member.update(paused_until: "2022-03-15") }

      it { expect(result).to eq(false) }
    end

    context "when the member has a paused_until date that is after the current date" do
      before { member.update(paused_until: "2022-05-15") }

      it { expect(result).to eq(true) }
    end
  end

  describe "#time_in_unit" do
    let(:result) { member.time_in_unit }
    let(:unit) { member.unit }

    before { travel_to("2022-05-15") }

    context "when the member was created on the date of the first sync" do
      before { member.update(created_at: unit.first_synced_on) }

      it { expect(result).to be_nil }
    end

    context "when the member was created after the date of the first sync" do
      before { member.update(created_at: unit.first_synced_on + 10.days) }

      it "returns the time from creation until now" do
        expect(result).to eq(12.days)
      end
    end
  end

  describe "#under_age?" do
    let(:result) { member.under_age? }

    context "when the member is below the minimum speaker age" do
      let(:member) { Member.new(birthdate: 7.years.ago) }
      it { expect(result).to eq(true) }
    end

    context "when the member has just reached the minimum speaker age" do
      let(:member) { Member.new(birthdate: Member::MINIMUM_SPEAKER_AGE.years.ago) }
      it { expect(result).to eq(false) }
    end

    context "when the member has reached it but is not yet in the youth programs" do
      let(:member) { Member.new(birthdate: 10.years.ago) }
      it { expect(result).to eq(false) }
    end

    context "when the member is youth age" do
      let(:member) { Member.new(birthdate: 15.years.ago) }
      it { expect(result).to eq(false) }
    end

    context "when the member is older" do
      let(:member) { Member.new(birthdate: 90.years.ago) }
      it { expect(result).to eq(false) }
    end
  end

  describe "matching household entries" do
    let(:unit) { units(:sunny_hills) }
    let(:household) { unit.households.create!(name: "Newcomer, Alma & Beth") }

    it "claims an entry the household directory named before the member existed" do
      entry = household.household_members.create!(name: "Newcomer, Alma", position: 0, parent: true)

      member = unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 40.years.ago.to_date)

      expect(entry.reload.member).to eq(member)
    end

    it "claims an entry when a member is renamed onto it" do
      entry = household.household_members.create!(name: "Newcomer, Beth", position: 0)
      member = unit.members.create!(name: "Elsewhere, Beth", gender: :female, birthdate: 40.years.ago.to_date)
      expect(entry.reload.member).to be_nil

      member.update!(name: "Newcomer, Beth")

      expect(entry.reload.member).to eq(member)
    end

    it "releases the link rather than guessing when a namesake appears" do
      entry = household.household_members.create!(name: "Newcomer, Alma", position: 0)
      unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 40.years.ago.to_date)
      expect(entry.reload.member).to be_present

      unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 41.years.ago.to_date)

      expect(entry.reload.member).to be_nil
    end

    it "claims the entry back once the duplicate is merged away" do
      entry = household.household_members.create!(name: "Newcomer, Alma", position: 0, parent: true)
      keep = unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 40.years.ago.to_date)
      dupe = unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 41.years.ago.to_date)
      expect(entry.reload.member).to be_nil

      Members::Merger.call(keep: keep, remove: dupe)

      expect(entry.reload.member).to eq(keep)
    end

    context "when one namesake has moved out" do
      let!(:moved) do
        unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 41.years.ago.to_date,
                             synced_on: unit.last_synced_on - 1.month)
      end

      it "links the entry to the member in the latest import" do
        entry = household.household_members.create!(name: "Newcomer, Alma", position: 0, member: moved)

        current = unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 40.years.ago.to_date,
                                       synced_on: unit.last_synced_on)

        expect(entry.reload.member).to eq(current)
      end

      it "keeps the entry with the current member when the moved one is saved" do
        current = unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 40.years.ago.to_date,
                                       synced_on: unit.last_synced_on)
        entry = household.household_members.create!(name: "Newcomer, Alma", position: 0, member: current)

        moved.touch

        expect(entry.reload.member).to eq(current)
      end
    end

    it "stays unlinked when both namesakes are in the latest import" do
      entry = household.household_members.create!(name: "Newcomer, Alma", position: 0)
      2.times do |i|
        unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: (40 + i).years.ago.to_date,
                             synced_on: unit.last_synced_on)
      end

      expect(entry.reload.member).to be_nil
    end

    it "leaves an entry that is already matched alone" do
      taken = unit.members.create!(name: "Newcomer, Alma", gender: :female, birthdate: 40.years.ago.to_date)
      entry = household.household_members.create!(name: "Newcomer, Alma", position: 0, member: taken)

      taken.touch

      expect(entry.reload.member).to eq(taken)
    end
  end

  describe "#child?" do
    it "covers the minimum speaker age up to the youth programs, which start in the year a child turns 12" do
      expect(Member.new(birthdate: 9.years.ago)).to be_child
      expect(Member.new(birthdate: 11.years.ago.beginning_of_year)).to be_child
    end

    it "excludes anyone already in the youth programs" do
      expect(Member.new(birthdate: 13.years.ago)).not_to be_child
    end

    it "is false without a birthdate" do
      expect(Member.new(birthdate: nil)).not_to be_child
    end
  end

  describe "#speaker_category" do
    it "calls anyone not yet in the youth programs a child" do
      expect(Member.new(birthdate: 9.years.ago).speaker_category).to eq(:child)
      expect(Member.new(birthdate: (Member::YOUTH_AGE - 1).years.ago.beginning_of_year).speaker_category).to eq(:child)
    end

    it "calls anyone in the youth programs but not yet an adult a youth" do
      expect(Member.new(birthdate: 15.years.ago).speaker_category).to eq(:youth)
    end

    it "calls those turning 18 this year a youth until June 1, and an adult from then" do
      member = Member.new(birth_year: 2008)

      travel_to(Date.new(2026, 5, 31)) { expect(member.speaker_category).to eq(:youth) }
      travel_to(Date.new(2026, 6, 1)) { expect(member.speaker_category).to eq(:adult) }
    end

    it "calls everyone else an adult" do
      expect(Member.new(birthdate: 40.years.ago).speaker_category).to eq(:adult)
      expect(Member.new(birthdate: nil).speaker_category).to eq(:adult)
    end
  end

  describe ".in_speaker_category" do
    # On 2026-06-15, children were born in 2015 or later, and youth in 2009 through 2014.
    let(:today) { Date.new(2026, 6, 15) }
    let(:unit) { units(:sunny_hills) }
    let!(:members_by_birth_year) do
      [2018, 2015, 2014, 2009, 2008, 1980].index_with do |year|
        unit.members.create!(name: "Born, #{year}", gender: :female, birth_year: year)
      end
    end
    let(:members) { unit.members.where(id: members_by_birth_year.values.map(&:id)) }

    around { |example| travel_to(today) { example.run } }

    def birth_years_in(category)
      members.in_speaker_category(category).map(&:birth_year)
    end

    it "splits members at the January and June cutoffs" do
      expect(birth_years_in(:child)).to contain_exactly(2018, 2015)
      expect(birth_years_in(:youth)).to contain_exactly(2014, 2009)
      expect(birth_years_in(:adult)).to contain_exactly(2008, 1980)
    end

    context "when it is not yet June 1" do
      let(:today) { Date.new(2026, 5, 31) }

      it "keeps those turning 18 this year in the youth" do
        expect(birth_years_in(:youth)).to contain_exactly(2014, 2009, 2008)
        expect(birth_years_in(:adult)).to contain_exactly(1980)
      end
    end

    it "agrees with #speaker_category for every member" do
      %i[child youth adult].each do |category|
        expect(members.in_speaker_category(category).map(&:speaker_category).uniq).to eq([category])
      end
      expect(%i[child youth adult].sum { members.in_speaker_category(it).count }).to eq(members.count)
    end

    it "rejects an unknown category" do
      expect { members.in_speaker_category(:primary) }.to raise_error(ArgumentError, /unknown speaker category/)
    end
  end

  describe "bands" do
    let(:today) { Date.new(2026, 6, 15) }
    let(:unit) { units(:sunny_hills) }
    # Birth year, gender, and the band expected on 2026-06-15.
    let(:expected_bands) do
      [
        [2015, :female, "primary"],
        [2014, :male, "deacons"],
        [2013, :male, "deacons"],
        [2012, :male, "teachers"],
        [2011, :male, "teachers"],
        [2010, :male, "priests"],
        [2009, :male, "priests"],
        [2008, :male, "young_adults_18_24"],
        [2014, :female, "builders_of_faith"],
        [2012, :female, "messengers_of_hope"],
        [2009, :female, "gatherers_of_light"],
        [2008, :female, "young_adults_18_24"],
        [2002, :male, "young_adults_18_24"],
        [2001, :male, "young_adults_25_29"],
        [1997, :female, "young_adults_25_29"],
        [1996, :female, "30s"],
        [1950, :female, "70s"],
        [1926, :male, "100s"],
      ]
    end
    let!(:members) do
      expected_bands.map do |birth_year, gender, _band|
        unit.members.create!(name: "Born, #{gender} #{birth_year}", gender: gender, birth_year: birth_year)
      end
    end
    let(:all_members) { unit.members.where(id: members.map(&:id)) }

    around { |example| travel_to(today) { example.run } }

    describe "#band" do
      it "names the finest band for each member" do
        expect(members.map(&:band)).to eq(expected_bands.map(&:last))
      end

      context "when it is not yet June 1" do
        let(:today) { Date.new(2026, 5, 31) }

        it "keeps those turning 18 this year in the priests and Gatherers of Light" do
          turning_eighteen = members.select { it.birth_year == 2008 }

          expect(turning_eighteen.map(&:band)).to contain_exactly("priests", "gatherers_of_light")
        end
      end

      it "is nil without a birth year" do
        expect(Member.new(gender: :male).band).to be_nil
      end
    end

    describe ".in_band" do
      it "agrees with #band for every band" do
        (Member::BANDS.keys - ["young_adults"] + %w[30s 70s 100s]).each do |band|
          expect(all_members.in_band(band).map(&:name)).to match_array(members.select { it.band == band }.map(&:name)), band
        end
      end

      it "includes both young-adult bands in young_adults" do
        expect(all_members.in_band("young_adults").map(&:band).uniq)
          .to contain_exactly("young_adults_18_24", "young_adults_25_29")
      end

      it "finds no one in a decade nobody has reached" do
        expect(all_members.in_band("40s")).to be_empty
      end

      it "rejects an unknown band" do
        %w[elders 20s 7s youth].each do |band|
          expect { all_members.in_band(band) }.to raise_error(ArgumentError, /unknown band/)
        end
      end
    end
  end

  describe "#parents" do
    let(:unit) { units(:sunny_hills) }
    let(:household) { unit.households.create!(name: "Hill, Waylon & Wanda") }
    let(:child) { unit.members.create!(name: "Hill, Junior", gender: :male, birthdate: 9.years.ago.to_date) }
    let(:parent) { unit.members.create!(name: "Hill, Wanda", gender: :female, birthdate: 40.years.ago.to_date) }

    it "returns the adults their household is named for" do
      household.household_members.create!(name: parent.name, member: parent, position: 0, parent: true)
      household.household_members.create!(name: child.name, member: child, position: 1, listed_age: 9)

      expect(child.parents).to eq([parent])
    end

    it "never includes the member themselves" do
      household.household_members.create!(name: parent.name, member: parent, position: 0, parent: true)

      expect(parent.parents).to be_empty
    end

    it "is empty without a household" do
      expect(child.parents).to be_empty
    end
  end

  describe ".matching_name" do
    let(:unit) { units(:sunny_hills) }
    let!(:jane) { unit.members.create!(name: "Smithson, Jane Marie", gender: :female, birthdate: "1980-01-01") }
    let!(:john) { unit.members.create!(name: "Smith, John", gender: :male, birthdate: "1980-01-01") }
    let!(:percent) { unit.members.create!(name: "Odd 100% Name", gender: :male, birthdate: "1980-01-01") }

    def names_for(query)
      unit.members.where(id: [jane, john, percent].map(&:id)).matching_name(query).pluck(:name)
    end

    it "matches every word, in any order, ignoring case" do
      expect(names_for("jane smith")).to eq(["Smithson, Jane Marie"])
      expect(names_for("SMITH")).to contain_exactly("Smithson, Jane Marie", "Smith, John")
      expect(names_for("john marie")).to be_empty
    end

    it "treats LIKE wildcards in the query as plain characters" do
      expect(names_for("%")).to eq(["Odd 100% Name"])
      expect(names_for("_")).to be_empty
    end
  end

  describe "#age_group" do
    it "names each speaker category as clients do" do
      expect(Member.new(birthdate: 9.years.ago).age_group).to eq("primary")
      expect(Member.new(birthdate: 15.years.ago).age_group).to eq("youth")
      expect(Member.new(birthdate: 40.years.ago).age_group).to eq("adult")
    end
  end

  describe "claiming talks when saved" do
    let(:unit) { units(:sunny_hills) }
    let(:meeting) { unit.meetings.create!(date: Date.new(2026, 11, 8), meeting_type: :sacrament_meeting) }
    let!(:talk) { meeting.talks.create!(speaker_name: "Zz, Pat") }

    def namesake(born, synced_on: unit.last_synced_on)
      unit.members.create!(name: "Zz, Pat", gender: :female, birth_year: born, synced_on: synced_on)
    end

    it "claims the unlinked talks of its name" do
      pat = namesake(1980)
      expect(talk.reload.member).to eq(pat)
    end

    it "leaves a talk already linked to a namesake alone" do
      first = namesake(1980)
      namesake(1990)

      expect(talk.reload.member).to eq(first)
    end

    it "claims none when another member in the ward shares the name" do
      namesake(1980)
      second = namesake(1990)
      talk.update_column(:member_id, nil)

      second.update!(phone_number: "555-0100")

      expect(talk.reload.member).to be_nil
    end

    it "claims none when a namesake who has moved out is saved" do
      namesake(1980)
      talk.update_column(:member_id, nil)

      namesake(1990, synced_on: unit.last_synced_on - 1.month)

      expect(talk.reload.member).to be_nil
    end
  end
end
