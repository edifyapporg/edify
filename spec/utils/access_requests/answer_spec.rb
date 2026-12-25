require "rails_helper"

RSpec.describe AccessRequests::Answer do
  subject(:answer) { described_class.new(access_request: access_request, answered_by: answered_by) }

  let(:access_request) { access_requests(:access_request_1) }
  let(:answered_by) { users(:sunny_bishopric) }
  let(:requester) { access_request.user }
  let(:unit) { access_request.unit }

  describe "#approve" do
    it "records the answer and gives the requester the role and ward" do
      freeze_time do
        expect(answer.approve(role: "clerk")).to be(true)
        expect(access_request.reload).to have_attributes(
          approved_at: Time.current, approved_by: answered_by.id, approved_role: "clerk", rejected_at: nil, rejected_by: nil
        )
      end
      expect(requester.reload).to have_attributes(role: "clerk", unit: unit)
    end

    it "queues the approval emails" do
      expect { answer.approve(role: "clerk") }
        .to have_enqueued_job(UnitAccessApprovalJob).once.with(unit: unit, user: requester)
    end

    it "clears an earlier rejection" do
      access_request.update!(rejected_at: 1.day.ago, rejected_by: answered_by.id)
      answer.approve(role: "music")
      expect(access_request.reload).to be_approved
      expect(access_request.rejected_by).to be_nil
    end

    [nil, "", "admin"].each do |role|
      it "refuses the role #{role.inspect}, changing and sending nothing" do
        expect { expect(answer.approve(role: role)).to be(false) }.not_to have_enqueued_job
        expect(access_request.errors[:approved_role]).to be_present
        expect(access_request.reload).to be_pending
        expect(requester.reload).to have_attributes(role: nil, unit: nil)
      end
    end
  end

  describe "#reject" do
    it "records the answer and leaves the requester without a ward" do
      freeze_time do
        expect(answer.reject).to be(true)
        expect(access_request.reload).to have_attributes(
          approved_at: nil, approved_by: nil, approved_role: nil, rejected_at: Time.current, rejected_by: answered_by.id
        )
      end
      expect(requester.reload).to have_attributes(role: nil, unit: nil)
    end

    it "queues the rejection emails" do
      expect { answer.reject }.to have_enqueued_job(UnitAccessRejectionJob).once.with(unit: unit, user: requester)
    end
  end
end
