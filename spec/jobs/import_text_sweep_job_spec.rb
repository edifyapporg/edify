require "rails_helper"

RSpec.describe ImportTextSweepJob, type: :job do
  def import(created_at:, status: :finished)
    units(:sunny_hills).import_jobs.create!(status: status, data_string: "Pasted", created_at: created_at,
                                            succeeded_count: 5, logs: "Saved: Doe, Jane")
  end

  it "deletes the text of imports older than a day, whatever became of them, and keeps their results" do
    old = [import(created_at: 3.years.ago), import(created_at: 25.hours.ago, status: :loading)]
    files = old.map { it.raw_data.blob }

    perform_enqueued_jobs { described_class.perform_later }

    expect(ImportJob.find(old.map(&:id)).map { it.raw_data.attached? }).to eq([false, false])
    expect(files.map { it.service.exist?(it.key) }).to eq([false, false])
    expect(old.first.reload).to have_attributes(status: "finished", succeeded_count: 5, logs: "Saved: Doe, Jane")
  end

  it "keeps the text of a recent import, which may still be waiting to run" do
    recent = import(created_at: 23.hours.ago, status: :waiting)

    perform_enqueued_jobs { described_class.perform_later }

    expect(ImportJob.find(recent.id).data_string).to eq("Pasted")
  end
end
