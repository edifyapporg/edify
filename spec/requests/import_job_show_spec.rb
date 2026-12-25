require "rails_helper"

RSpec.describe "An import's page" do
  let(:unit) { units(:sunny_hills) }
  let(:page_html) { response.parsed_body }

  before { login_as users(:sunny_clerk), scope: :user }

  def create_import(**attributes)
    unit.import_jobs.create!(kind: :individuals, owner: users(:sunny_bishopric), data_string: "pasted", **attributes)
  end

  context "when some rows couldn't be saved" do
    let(:import_job) do
      error = { title: "Member could not be saved",
                detail: { row_index: 12, attributes: { name: "Doe, Jane", phone_number: "[FILTERED]" },
                          messages: ["Gender can't be blank"] } }
      create_import(status: :failed, row_count: 3, succeeded_count: 2, failed_count: 1, error_message: [error].to_json,
                    logs: "Saved:   Roe, Sam\nSaved:   Poe, Ada\n** Failed: Doe, Jane **\n")
    end

    before { get import_job_path(import_job) }

    it "says what was saved, and that the Moved and New badges weren't updated" do
      summary = page_html.at_css("#import_summary").text.squish
      expect(summary).to include("Saved 2 of 3 members. 1 member couldn't be saved")
      expect(summary).to include("the Moved and New badges weren't updated")
    end

    it "lists the row that failed, with what to do, and no raw error data" do
      problems = page_html.at_css("#import_problems").text.squish
      expect(problems).to include("Row 12: Doe, Jane", "Gender can't be blank", "You can add the member by hand.")
      expect(response.body).not_to include("[FILTERED]", "row_index", "could not be saved")
    end

    it "keeps every row of the import behind a summary, closed" do
      log = page_html.at_css("details#import_log")
      expect(log["open"]).to be_nil
      expect(log.text).to include("Every row of this import", "Failed: Doe, Jane")
    end
  end

  context "when nothing could be read from the paste" do
    let(:import_job) do
      create_import(status: :failed, error_message: ["Raw data could not be parsed. Please ensure you have " \
                                                     "copy/pasted the entire member list."].to_json)
    end

    before { get import_job_path(import_job) }

    it "says nothing was saved, and how to fix the paste" do
      expect(page_html.at_css("#import_summary").text).to include("Nothing was saved.")
      expect(page_html.at_css("#import_problems").text.squish)
        .to include("Part of the list is missing", "Copy the whole page from LCR again.")
    end

    it "shows no log when the import saved no rows" do
      expect(page_html.at_css("#import_log")).to be_nil
    end
  end

  context "when the import is still running" do
    it "says so" do
      get import_job_path(create_import(status: :loading))
      expect(page_html.at_css("#import_summary").text).to include("still running")
    end
  end
end
