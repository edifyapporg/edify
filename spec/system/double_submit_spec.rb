require "rails_helper"

# Forms that opt out of Turbo (data-turbo="false") are submitted by the browser, so nothing else stops a
# second click from sending the form again while the first request is still running.
describe "Submitting a form that Turbo doesn't handle", :js do
  let(:user) { users(:sunny_bishopric) }

  before do
    login_as user, scope: :user

    # Keep the first request running long enough for the second click to land.
    allow_any_instance_of(Settings::ApiTokensController).to receive(:create).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
      sleep 1
      original.call(*args)
    end
  end

  it "sends it once when the button is double-clicked" do
    visit settings_api_tokens_path
    fill_in "Name", with: "Laptop"
    check "api_token_guidance_acknowledged"

    page.execute_script(<<~JS)
      const button = document.querySelector("input[type=submit][value='Create Token']")
      button.click()
      setTimeout(() => button.click(), 200)
    JS

    expect(page).to have_css("#created_api_token")
    expect(user.api_tokens.count).to eq(1)
  end

  # Chrome and Safari can restore a page from their back-forward cache, buttons and all. Headless Chrome reloads
  # it instead, so this sends the event the browser would.
  it "turns the button back on when the user comes back to the page" do
    visit settings_api_tokens_path
    page.execute_script(<<~JS)
      const form = document.querySelector("input[type=submit][value='Create Token']").form
      form.target = "hold"
      document.body.insertAdjacentHTML("beforeend", "<iframe name='hold' hidden></iframe>")
    JS
    fill_in "Name", with: "Laptop"
    click_button "Create Token"
    expect(page).to have_button("Create Token", disabled: true)

    page.execute_script("window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }))")

    expect(page).to have_button("Create Token", disabled: false)
  end
end
