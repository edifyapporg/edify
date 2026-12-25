require "rails_helper"

RSpec.describe ::ImportJobOverviewSerializer do
  let(:import_job) do
    ::ImportJob.new(
      unit: units(:sunny_hills), owner: users(:sunny_clerk), kind: :households, status: :failed, status_text: "Zz text",
      row_count: 10, succeeded_count: 7, failed_count: 2, ignored_count: 1, elapsed_seconds: 4,
      created_at: Time.zone.local(2026, 12, 1, 9), started_at: Time.zone.local(2026, 12, 1, 9, 1),
      logs: "Saved:   Zz, Member", error_message: '["Zz, Member could not be saved"]'
    )
  end

  it "gives the ward, status, counts and times, without the logs, the error or who ran it" do
    expect(described_class.call(import_job)).to eq(
      unit_name: "Sunny Hills 3rd Ward", kind: "households", status: "failed",
      row_count: 10, succeeded_count: 7, failed_count: 2, ignored_count: 1,
      created_at: Time.zone.local(2026, 12, 1, 9).iso8601, started_at: Time.zone.local(2026, 12, 1, 9, 1).iso8601,
      elapsed_seconds: 4
    )
  end

  it "gives null times for an import that hasn't started" do
    import_job.assign_attributes(status: :waiting, started_at: nil, elapsed_seconds: nil)
    expect(described_class.call(import_job)).to include(started_at: nil, elapsed_seconds: nil)
  end
end
