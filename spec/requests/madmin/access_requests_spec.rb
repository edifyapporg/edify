require "rails_helper"

RSpec.describe "Madmin access requests" do
  let(:access_request) { access_requests(:access_request_1) }
  let(:requester) { access_request.user }
  let(:unit) { access_request.unit }
  let(:user) { users(:admin) }
  let(:page_path) { "/madmin/access_requests/#{access_request.id}" }

  before { login_as user, scope: :user }

  def buttons
    response.parsed_body.css("header input[type=submit], header button").map { it["value"] || it.text.squish }
  end

  it "offers Approve, with every role, and Reject on a pending request" do
    get page_path
    expect(buttons).to include("Approve", "Reject")
    expect(response.parsed_body.css("select[name=role] option").pluck("value"))
      .to eq(["", "bishopric", "clerk", "music", "program"])
  end

  it "approves a request, recording the site admin and queuing the emails" do
    expect { put "#{page_path}/approve", params: { role: "bishopric" } }
      .to have_enqueued_job(UnitAccessApprovalJob).once.with(unit: unit, user: requester)

    expect(response).to redirect_to(page_path)
    expect(access_request.reload).to have_attributes(approved_role: "bishopric", approved_by: user.id)
    expect(requester.reload).to have_attributes(role: "bishopric", unit: unit)
  end

  it "refuses to approve without a role, sending nothing" do
    expect { put "#{page_path}/approve", params: { role: "" } }.not_to have_enqueued_job

    expect(flash[:alert]).to include("Approved role must exist")
    expect(access_request.reload).to be_pending
  end

  it "rejects a request, recording the site admin and queuing the emails" do
    expect { put "#{page_path}/reject" }
      .to have_enqueued_job(UnitAccessRejectionJob).once.with(unit: unit, user: requester)

    expect(response).to redirect_to(page_path)
    expect(access_request.reload).to be_rejected
    expect(access_request.rejected_by).to eq(user.id)
  end

  it "tells the requester in a ward with no bishopric user" do
    unit.users.approvers.find_each { it.update!(role: :clerk) }

    perform_enqueued_jobs(only: UnitAccessApprovalJob) { put "#{page_path}/approve", params: { role: "bishopric" } }

    expect(requester.notifications.map(&:type)).to eq(["AccessRequestApprovedNotification::Notification"])
  end

  context "with a request already answered" do
    before { access_request.update!(rejected_at: 1.day.ago, rejected_by: users(:sunny_bishopric).id) }

    it "offers no buttons to answer it" do
      get page_path
      expect(response).to have_http_status(:ok)
      expect(buttons).not_to include("Approve", "Reject")
    end

    %w[approve reject].each do |action|
      it "refuses to #{action} it, sending nothing" do
        expect { put "#{page_path}/#{action}", params: { role: "clerk" } }.not_to have_enqueued_job

        expect(flash[:alert]).to eq("This request has already been answered.")
        expect(access_request.reload).to be_rejected
        expect(access_request.rejected_by).to eq(users(:sunny_bishopric).id)
      end
    end
  end

  it "keeps the answer out of the edit form, and ignores it when submitted" do
    get "#{page_path}/edit"
    names = response.parsed_body.css("form [name^=access_request]").pluck("name").join(" ")
    expect(names).to include("user_id", "unit_id")
    expect(names).not_to match(/approved|rejected/)

    put page_path, params: { access_request: { approved_at: Time.current, approved_role: "clerk", unit_id: unit.id } }
    expect(access_request.reload).to be_pending
    expect(requester.reload.unit).to be_nil
  end

  context "with a leader who is not a site admin" do
    let(:user) { users(:sunny_bishopric) }

    %w[approve reject].each do |action|
      it "refuses to #{action}" do
        expect { put "#{page_path}/#{action}", params: { role: "clerk" } }.not_to have_enqueued_job
        expect(response).to redirect_to("/")
        expect(access_request.reload).to be_pending
      end
    end
  end
end
