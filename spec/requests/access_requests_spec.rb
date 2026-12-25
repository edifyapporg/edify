require "rails_helper"

RSpec.describe "Access requests" do
  describe "asking to join a ward" do
    let(:user) { users(:new_unit) }
    let(:page) { response.parsed_body }

    before { login_as user, scope: :user }

    def ask(unit_name)
      post access_requests_path, params: { access_request: { unit_name: unit_name } }
    end

    it "sends the request however the ward's name is capitalized or spaced" do
      units(:sunny_hills).members.first.update_column(:email, user.email)
      ask(" sunny  hills 3RD ward")

      expect(response).to redirect_to(root_path)
      expect(user.reload.access_request.unit).to eq(units(:sunny_hills))
    end

    it "says when the ward's members haven't been imported, and keeps the name typed" do
      Unit.create!(name: "Maple Creek Ward")
      ask("maple creek ward")

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css("[role=alert]").text).to include("Maple Creek Ward is in Edify", "haven't been imported yet")
      expect(page.at_css("input[name='access_request[unit_name]']")["value"]).to eq("maple creek ward")
    end

    it "says when no ward has the name, escaping what was typed" do
      ask("<b>Quail Run</b>")

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at_css("[role=alert]").text).to include('no ward named "<b>Quail Run</b>"')
      expect(page.at_css("[role=alert] b")).to be_nil
    end
  end

  describe "answering a request" do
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
end
