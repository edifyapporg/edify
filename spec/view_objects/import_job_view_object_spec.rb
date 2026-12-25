require "rails_helper"

RSpec.describe ImportJobViewObject do
  subject(:view) { described_class.new(import_job) }

  let(:unit) { units(:sunny_hills) }
  let(:import_job) do
    unit.import_jobs.new(kind: kind, status: status, row_count: 10, succeeded_count: succeeded, failed_count: failed,
                         error_message: error_message)
  end
  let(:kind) { :individuals }
  let(:status) { :failed }
  let(:succeeded) { 8 }
  let(:failed) { 2 }
  let(:error_message) { nil }

  # The shape the importer stores for a row it couldn't save.
  def row_error(row, name, *messages)
    { title: "Member could not be saved",
      detail: { row_index: row, attributes: { name: name, phone_number: "[FILTERED]" }, messages: messages } }
  end

  describe "#outcome" do
    it "is finished for a finished import" do
      import_job.status = :finished
      expect(view.outcome).to eq(:finished)
    end

    it "is partly failed when a failed import saved some rows" do
      expect(view.outcome).to eq(:partly_failed)
    end

    it "is failed when a failed import saved nothing" do
      import_job.succeeded_count = 0
      expect(view.outcome).to eq(:failed)
    end

    it "is running while the import is under way" do
      import_job.status = :loading
      expect(view.outcome).to eq(:running)
    end
  end

  describe "#badges_not_updated?" do
    it "is true for a partly failed Individuals import" do
      expect(view.badges_not_updated?).to be(true)
    end

    it "is false for a Households import, which never moves the badges" do
      import_job.kind = :households
      expect(view.badges_not_updated?).to be(false)
    end

    it "is false for a finished import" do
      import_job.status = :finished
      expect(view.badges_not_updated?).to be(false)
    end
  end

  describe "#problems" do
    it "is empty without errors" do
      expect(view.problems).to be_empty
    end

    context "with rows that couldn't be saved" do
      let(:error_message) do
        [row_error(12, "Doe, Jane", "Gender can't be blank"),
         row_error(3, "Roe, Sam", "Birth year can't be blank"),
         row_error(7, "Poe, Ada", "Something unexpected")].to_json
      end

      it "lists each row in order, with its name, what happened and what to do" do
        expect(view.problems.map(&:to_h)).to eq(
          [{ row: 3, name: "Roe, Sam", message: "Birth year can't be blank",
             advice: "LCR's list didn't include a birth date. You can add the member by hand." },
           { row: 7, name: "Poe, Ada", message: "Something unexpected", advice: described_class::GENERIC_ADVICE },
           { row: 12, name: "Doe, Jane", message: "Gender can't be blank",
             advice: "LCR's list didn't include a gender. You can add the member by hand." }]
        )
      end

      it "never passes on the row's other attributes" do
        expect(view.problems.map(&:to_h).to_s).not_to include("FILTERED")
      end
    end

    context "with a problem in the whole paste" do
      let(:error_message) do
        ["Raw data has been filtered. Please ensure you have scrolled to the bottom of the member list before copying.",
         "Raw data did not contain expected header Birth Date"].to_json
      end

      it "explains each in plain words, with the fix" do
        expect(view.problems.map { |problem| [problem.message, problem.advice] }).to eq(
          [["LCR's list was filtered or hadn't finished loading.",
            "Clear any search or filter in LCR, scroll to the very bottom of the list, and copy it again."],
           ["The paste is missing LCR's Birth Date column.", "Copy the Individuals tab with that column showing."]]
        )
      end
    end

    context "with a Households import that didn't run" do
      let(:error_message) { [::ImporterJob::NOT_RUN_MESSAGE].to_json }

      it "shows the importer's own sentence, which already says what to do" do
        expect(view.problems.map(&:to_h)).to eq([{ row: nil, name: nil, message: ::ImporterJob::NOT_RUN_MESSAGE,
                                                   advice: nil }])
      end
    end

    context "with an error that isn't JSON" do
      let(:error_message) { "Something broke" }

      it "shows it as it is" do
        expect(view.problems.map(&:message)).to eq(["Something broke"])
      end
    end
  end
end
