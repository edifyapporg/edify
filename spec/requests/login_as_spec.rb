require "rails_helper"

# Rails loads routes lazily in tests, and Devise sets up how it stores the signed-in user only once they load. If the
# first request of a run signs in with login_as before that, the session holds the whole User and the next request
# can't read it. Run alone, this spec makes that first request. Its paths are strings because calling a route helper
# such as members_path would load the routes first.
RSpec.describe "Signing in with login_as" do
  it "keeps the user signed in across requests" do
    login_as users(:sunny_bishopric), scope: :user

    get "/members"
    expect(response).to have_http_status(:ok)

    get "/meetings"
    expect(response).to have_http_status(:ok)
  end
end
