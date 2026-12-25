require "rails_helper"

RSpec.describe "Answering access requests" do
  let(:access_request) { access_requests(:access_request_1) }
  let(:requester) { access_request.user }
  let(:bishopric) { users(:sunny_bishopric) }

  before { login_as bishopric, scope: :user }

  it "approves a request, recording who approved it and queuing the emails" do
    expect { put approve_access_request_path(access_request), params: { role: "clerk" } }
      .to have_enqueued_job(UnitAccessApprovalJob).once.with(unit: access_request.unit, user: requester)
    expect(response).to redirect_to(users_path)
    expect(access_request.reload).to have_attributes(approved_role: "clerk", approved_by: bishopric.id)
  end

  it "shows the review page again when no role is chosen, and sends nothing" do
    expect { put approve_access_request_path(access_request), params: { role: "" } }.not_to have_enqueued_job
    expect(response).to have_http_status(:unprocessable_content)
    expect(access_request.reload).to be_pending
  end

  it "rejects a request, recording who rejected it and queuing the emails" do
    expect { put reject_access_request_path(access_request) }
      .to have_enqueued_job(UnitAccessRejectionJob).once.with(unit: access_request.unit, user: requester)
    expect(response).to redirect_to(users_path)
    expect(access_request.reload).to be_rejected
    expect(access_request.rejected_by).to eq(bishopric.id)
  end
end
