require "rails_helper"

RSpec.describe "What Edify is, on the home page" do
  let(:description) { I18n.t("views.home.visitor.description") }

  it "describes Edify to a visitor, and to search engines and link previews" do
    get "/"

    page = response.parsed_body
    expect(page.at_css("main").text).to include(description)
    expect(page.at_css("head meta[name=description]")["content"]).to eq(description)
    expect(page.at_css("head meta[property='og:description']")["content"]).to eq(description)
  end

  %i[sunny_bishopric unassigned new_unit admin].each do |user|
    it "does not show it to the signed-in #{user} user" do
      login_as users(user), scope: :user
      get "/"

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("Plan sacrament meeting speakers and music")
      expect(response.parsed_body.at_css("meta[name=description]")).to be_nil
    end
  end
end
