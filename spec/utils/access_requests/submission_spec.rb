require "rails_helper"

RSpec.describe AccessRequests::Submission do
  subject(:submission) { described_class.new(user: user, unit_name: unit_name) }

  let(:user) { users(:new_unit) }
  let(:unit) { units(:sunny_hills) }
  let(:unit_name) { unit.name }

  def put_on_list(email)
    unit.members.first.update_column(:email, email)
  end

  it "records the request and queues the emails to the bishopric" do
    put_on_list(user.email.upcase)

    expect { expect(submission.submit).to be(true) }
      .to have_enqueued_job(UnitAccessRequestJob).once.with(unit: unit, user: user)
    expect(submission.failure).to be_nil
    expect(FailedAccessRequest.count).to eq(0)
    expect(user.reload.access_request).to have_attributes(unit: unit, status: :pending)
  end

  it "replaces a rejected request" do
    put_on_list(user.email)
    rejected = units(:pleasant_forest).access_requests.create!(user: user, rejected_at: 1.day.ago, rejected_by: 1)

    submission.submit

    expect(AccessRequest.where(user: user).pluck(:unit_id)).to eq([unit.id])
    expect(AccessRequest).not_to exist(rejected.id)
  end

  shared_examples "a failed request" do |failure|
    it "fails with #{failure}, sending nothing and recording only the failure" do
      expect { expect(submission.submit).to be(false) }.not_to have_enqueued_job
      expect(submission.failure).to eq(failure)
      expect(user.reload.access_request).to be_nil
      expect(FailedAccessRequest.all.map { [it.user, it.unit, it.reason] }).to eq([[user, submission.unit, failure.to_s]])
    end
  end

  context "when no ward has the name" do
    let(:unit_name) { "Quail Run Ward" }

    it_behaves_like "a failed request", :ward_not_found
  end

  context "when the ward has no members" do
    let(:unit) { Unit.create!(name: "Maple Creek Ward") }

    it_behaves_like "a failed request", :ward_has_no_members
  end

  context "when the user's email isn't on the ward's list" do
    it_behaves_like "a failed request", :email_not_on_list
  end

  context "when the user's email matches one on the list only as a pattern" do
    before do
      user.update_column(:email, "a_b@example.com")
      put_on_list("axb@example.com")
    end

    it_behaves_like "a failed request", :email_not_on_list
  end
end
