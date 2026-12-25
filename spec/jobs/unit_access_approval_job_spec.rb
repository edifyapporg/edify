require "rails_helper"

RSpec.describe UnitAccessApprovalJob, type: :job do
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

      recipient_ids = UnitAccessApprovalNotification.last.notifications.map(&:recipient_id)
      expect(recipient_ids).to match_array(unit.users.approvers.pluck(:id))
    end

    it "tells the requester about the ward" do
      subject.perform(unit: unit, user: requester)

      expect(AccessRequestApprovedNotification.last.notifications.map(&:recipient)).to eq([requester])
    end

    it "sends someone approved into the bishopric only the requester's notice" do
      requester.update!(unit: unit, role: :bishopric)
      subject.perform(unit: unit, user: requester)

      expect(requester.notifications.map(&:type)).to eq(["AccessRequestApprovedNotification::Notification"])
      expect(UnitAccessApprovalNotification.last.notifications.map(&:recipient)).to eq([users(:sunny_bishopric)])
    end

    it "tells the requester when the ward has no other approver" do
      unit.users.approvers.find_each { it.update!(role: :clerk) }
      requester.update!(unit: unit, role: :bishopric)

      expect { subject.perform(unit: unit, user: requester) }.to change(Noticed::Notification, :count).by(1)
      expect(requester.notifications.map(&:type)).to eq(["AccessRequestApprovedNotification::Notification"])
    end
  end
end
