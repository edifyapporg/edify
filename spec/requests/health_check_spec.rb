require "rails_helper"

describe "Health check" do
  it "answers 200 at /up without signing in" do
    get "/up"

    expect(response).to have_http_status(:ok)
  end
end
