require "rails_helper"

RSpec.describe AccessRequests::Pending do
  subject(:rows) { described_class.new.call }

  let(:request) { access_requests(:access_request_1) }

  around { |example| travel_to(Time.zone.local(2026, 12, 24, 12)) { example.run } }

  before { request.update!(created_at: Time.zone.local(2026, 12, 20, 23, 30)) }

  it "gives the ward, the requester, the wait and whether anyone can answer" do
    expect(rows).to eq([described_class::Row.new(
      unit_name: "Sunny Hills 3rd Ward", requester_name: "Unassigned User", requested_on: Date.new(2026, 12, 20),
      days_waiting: 4, has_approver: true
    )])
  end

  it "leaves out a rejected request" do
    request.update!(rejected_at: Time.current, rejected_by: users(:sunny_bishopric).id)
    expect(rows).to be_empty
  end

  it "leaves out an approved request" do
    request.update!(approved_at: Time.current, approved_by: users(:sunny_bishopric).id, approved_role: "clerk")
    expect(rows).to be_empty
  end

  it "says a ward whose users are not in the bishopric has no approver" do
    users(:sunny_bishopric).update!(role: :clerk)
    expect(rows.sole.has_approver).to be(false)
  end

  it "puts requests nobody can answer first, then the longest waiting" do
    ward = Unit.create!(name: "Brand New Ward")
    request_to = lambda { |unit, name, days_ago|
      user = User.create!(first_name: name, last_name: "Zz", email: "#{name.downcase}@example.com", password: "password-1234")
      AccessRequest.create!(unit: unit, user: user, created_at: days_ago.days.ago)
    }
    request_to.call(units(:pleasant_forest), "Oldest", 30)
    request_to.call(ward, "Newer", 1)
    request_to.call(ward, "Older", 2)

    expect(rows.map(&:requester_name)).to eq(["Older Zz", "Newer Zz", "Oldest Zz", "Unassigned User"])
  end
end
