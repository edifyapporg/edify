require "rails_helper"

describe "The logo in the navigation bar", :js, type: :system do
  it "loads and links to the home page" do
    visit new_user_session_path

    within("nav.navbar") { expect(page).to have_link("Edify", href: root_path) }
    logo = find("nav.navbar .navbar-brand img[alt='Edify']")
    expect(page.evaluate_script("arguments[0].complete && arguments[0].naturalWidth > 0", logo)).to be(true)
  end
end
