require "rails_helper"

RSpec.describe UnitAccessRejectionJob, type: :job do
  subject { described_class.new }

  let(:unit) { units(:sunny_hills) }
  let(:requester) { users(:unassigned) }

  it "enqueues the job" do
    expect { described_class.perform_later(unit: unit, user: requester) }.to have_enqueued_job(described_class)
  end

  describe "#perform" do
    it "creates a notification for each approver and one for the requester" do
      expect do
        subject.perform(unit: unit, user: requester)
      end.to change(Noticed::Notification, :count).by(unit.users.approvers.count + 1)
    end

    it "tells the approvers about the requester" do
      subject.perform(unit: unit, user: requester)

      recipient_ids = UnitAccessRejectionNotification.last.notifications.map(&:recipient_id)
      expect(recipient_ids).to match_array(unit.users.approvers.pluck(:id))
    end

    it "tells the requester about the ward" do
      subject.perform(unit: unit, user: requester)

      expect(AccessRequestRejectedNotification.last.notifications.map(&:recipient)).to eq([requester])
    end
  end
end
