require "rails_helper"
require "edify/etl"

describe ::Edify::Etl::ImportManager do
  # The unit's sync dates decide who shows as Moved and who shows as New, so only reading the member list may move
  # them. Covers each way the importer is used: individuals alone, households alone, and both together, which runs
  # the individuals job first.
  let(:unit) { Unit.create!(name: "Sync Date Ward") }
  let(:first_day) { Date.new(2026, 10, 1) }
  let(:second_day) { Date.new(2026, 10, 2) }

  def import!(kind)
    import_job = unit.import_jobs.create!(status: :waiting, kind: kind)
    import_job.raw_data.attach(io: file_fixture("raw_#{kind == :individuals ? 'member' : 'household'}_list.txt").open,
                               filename: "raw_data.txt", content_type: "text/plain")
    described_class.perform!(import_job)
    expect(import_job.reload).to be_finished
  end

  def moved_members = unit.members.reload.select(&:not_in_most_recent_sync?)

  # Members created on the first sync were there from the start, so the app doesn't show them as New.
  def members_from_first_sync = unit.members.reload.select(&:created_on_first_sync?)

  context "with an individuals import" do
    it "sets both dates on the unit's first import" do
      travel_to(first_day) { import!(:individuals) }

      expect(unit.reload).to have_attributes(first_synced_on: first_day, last_synced_on: first_day)
    end

    it "moves only the last sync date on a later import" do
      travel_to(first_day) { import!(:individuals) }
      travel_to(second_day) { import!(:individuals) }

      expect(unit.reload).to have_attributes(first_synced_on: first_day, last_synced_on: second_day)
      expect(moved_members).to be_empty
    end
  end

  context "with a households import" do
    it "leaves the dates unset on a unit that has never imported its members" do
      travel_to(first_day) { import!(:households) }

      expect(unit.reload).to have_attributes(first_synced_on: nil, last_synced_on: nil)
    end

    it "leaves the dates alone, so no one shows as moved or new" do
      travel_to(first_day) { import!(:individuals) }
      from_first_sync_before = members_from_first_sync
      travel_to(second_day) { import!(:households) }

      expect(unit.reload).to have_attributes(first_synced_on: first_day, last_synced_on: first_day)
      expect(moved_members).to be_empty
      expect(members_from_first_sync).to eq(from_first_sync_before)
    end

    it "doesn't make a later first individuals import look like a second sync" do
      travel_to(first_day) { import!(:households) }
      travel_to(second_day) { import!(:individuals) }

      expect(unit.reload).to have_attributes(first_synced_on: second_day, last_synced_on: second_day)
      expect(members_from_first_sync).to match_array(unit.members)
    end
  end

  context "with both imported together" do
    it "sets the dates from the individuals import, and a later run moves no one" do
      travel_to(first_day) do
        import!(:individuals)
        import!(:households)
      end
      expect(unit.reload).to have_attributes(first_synced_on: first_day, last_synced_on: first_day)

      travel_to(second_day) do
        import!(:individuals)
        import!(:households)
      end
      expect(unit.reload).to have_attributes(first_synced_on: first_day, last_synced_on: second_day)
      expect(moved_members).to be_empty
    end
  end
end
