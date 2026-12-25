require "rails_helper"

RSpec.describe FailedAccessRequestSweepJob, type: :job do
  it "deletes only the failed requests older than 90 days" do
    old, recent = [91, 89].map do |days|
      FailedAccessRequest.create!(user: users(:new_unit), reason: :ward_not_found, created_at: days.days.ago)
    end

    described_class.new.perform

    expect(FailedAccessRequest).not_to exist(old.id)
    expect(FailedAccessRequest).to exist(recent.id)
  end
end
