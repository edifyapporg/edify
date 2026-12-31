require "rails_helper"

RSpec.describe "Privacy Policy and Terms of Service" do
  # The page's text, as a reader sees it, with line breaks closed up.
  def text
    response.parsed_body.at_css("article").text.squish
  end

  it "shows the Privacy Policy to someone who isn't signed in" do
    get "/privacy"

    expect(response).to have_http_status(:ok)
    expect(text).to include("Privacy Policy", "What Edify stores", "We'll reply within 30 days")
  end

  it "states how long the history of changes is kept, as HistorySweepJob keeps it" do
    get "/privacy"

    expect(HistorySweepJob::RETENTION).to eq(3.years)
    expect(text).to include("History of changes to meetings: three years")
  end

  it "shows the Terms of Service to someone who isn't signed in" do
    get "/terms"

    expect(response).to have_http_status(:ok)
    expect(text).to include("Terms of Service", "Who may use it", "State of Utah")
  end
end
