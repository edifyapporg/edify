require "rails_helper"

# The importer writes a failed row's details and the import page reads them, so this covers both together.
RSpec.describe Edify::Etl::ImportManager do
  let(:unit) { Unit.create!(name: "Fountain Valley Ward") }
  let(:problems) { ImportJobViewObject.new(import_job.reload).problems }

  def import(extractor, row)
    allow(extractor).to receive(:perform).and_return([row])
    described_class.perform!(import_job)
  end

  context "when a member can't be saved" do
    let(:import_job) { unit.import_jobs.create!(kind: :individuals, status: :waiting, data_string: "pasted") }

    before do
      import(Edify::Etl::ExtractMemberData,
             Edify::Etl::RawMemberRow.new("Doe, Jane", nil, Date.new(1980, 1, 1), "555-0100", "jane@example.com", true))
    end

    it "names the member and says what went wrong" do
      expect(problems.map { [it.row, it.name, it.message] }).to eq([[1, "Doe, Jane", "Gender can't be blank"]])
    end

    it "keeps none of the member's other details" do
      expect(import_job.reload.error_message).not_to match(/1980|555-0100|jane@example/)
    end
  end

  context "when a household can't be saved" do
    let(:import_job) { unit.import_jobs.create!(kind: :households, status: :waiting, data_string: "pasted") }

    it "names the household" do
      allow_any_instance_of(Household).to receive(:save).and_return(false) # rubocop:disable RSpec/AnyInstance
      import(Edify::Etl::ExtractHouseholdData,
             Edify::Etl::RawHousehold.new("Doe, John & Jane", ["1 Main St"], nil, nil, []))

      expect(problems.map(&:name)).to eq(["Doe, John & Jane"])
    end
  end
end
