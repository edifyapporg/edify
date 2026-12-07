require "rails_helper"

# A hand-edited search link that Ransack can't parse is the request's fault, so it gets a 400 rather than a 500.
RSpec.describe "A malformed search" do
  before do
    login_as users(:sunny_bishopric), scope: :user
    # Tests normally let exceptions through; this one checks the response a browser would get.
    Rails.application.env_config["action_dispatch.show_exceptions"] = :rescuable
  end

  after { Rails.application.env_config["action_dispatch.show_exceptions"] = :none }

  it "is a bad request on the members list" do
    get "/members?q[s][0]=name"

    expect(response).to have_http_status(:bad_request)
  end

  it "is a bad request on the talks list" do
    get "/talks?q[g]=x"

    expect(response).to have_http_status(:bad_request)
  end
end
