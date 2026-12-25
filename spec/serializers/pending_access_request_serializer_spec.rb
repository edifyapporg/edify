require "rails_helper"

RSpec.describe ::PendingAccessRequestSerializer do
  it "gives the ward, the requester's name, the wait and whether anyone can answer" do
    row = AccessRequests::Pending::Row.new(unit_name: "Sunny Hills 3rd Ward", requester_name: "Una Signed",
                                           requested_on: Date.new(2026, 12, 1), days_waiting: 23, has_approver: false)
    expect(described_class.call(row)).to eq(
      unit_name: "Sunny Hills 3rd Ward", requester_name: "Una Signed", requested_on: "2026-12-01", days_waiting: 23,
      has_approver: false
    )
  end
end
