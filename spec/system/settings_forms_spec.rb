require "rails_helper"

# Turbo submits the settings forms and turns each submit button off while its request runs.
describe "Settings forms submitted through Turbo", :js do
  let(:user) { users(:sunny_bishopric) }

  before { login_as user, scope: :user }

  # The page already shows what was typed, so wait for the reloaded form instead, whose Save Changes button starts
  # greyed out until something is edited again.
  def expect_form_reloaded(field_id)
    expect(page).to have_css("form:has(##{field_id}) input.disabled[value='Save Changes']")
  end

  it "leaves every form to Turbo" do
    [settings_preferences_path, settings_password_path, settings_avatar_path, settings_api_tokens_path].each do |path|
      visit path
      expect(page).to have_css("form input[type=submit]")
      expect(page).to have_no_css("[data-turbo='false']")
    end
  end

  describe "personal information" do
    it "saves a new name" do
      visit settings_preferences_path
      fill_in "Full name", with: "Renamed Leader"
      click_button "Save Changes"

      expect_form_reloaded("user_name")
      expect(page).to have_field("Full name", with: "Renamed Leader")
      expect(page).to have_current_path(settings_preferences_path)
      expect(user.reload.name).to eq("Renamed Leader")
    end

    it "doesn't ask for a phone number, which Edify never used" do
      visit settings_preferences_path

      expect(page).to have_field("Full name")
      expect(page).to have_no_field("user_phone_number")
      expect(page).to have_no_text("Phone")
    end
  end

  describe "email address" do
    it "asks for the password, then waits for the new address to be confirmed" do
      visit settings_password_path
      within("#change_email_form") do
        fill_in "New email address", with: "new-address@example.com"
        fill_in "Current password", with: "password"
        click_button "Change Email"
      end

      expect(page).to have_current_path(settings_password_path)
      expect(page).to have_text("Waiting for you to confirm new-address@example.com")
      expect(user.reload.unconfirmed_email).to eq("new-address@example.com")

      click_button "Cancel this change"
      expect(page).to have_text("The email change was cancelled")
      expect(page).to have_no_css("#pending_email_change")
    end
  end

  describe "password" do
    def change_password(current_password:)
      visit settings_password_path
      fill_in "Current Password", with: current_password
      fill_in "Password", with: "a-new-password-123"
      fill_in "Confirm Password", with: "a-new-password-123"
      within(find_field("Current Password").ancestor("form")) { click_button "Save Changes" }
    end

    it "changes the password" do
      change_password(current_password: "password")

      expect(page).to have_text("Your account has been updated successfully.")
      expect(page).to have_current_path(settings_password_path)
      expect(user.reload.valid_password?("a-new-password-123")).to be(true)
    end

    it "shows an error for a wrong current password" do
      change_password(current_password: "wrong")

      expect(page).to have_text("Current password is invalid")
      expect(page).to have_current_path(settings_password_path)
      expect(user.reload.valid_password?("password")).to be(true)
    end
  end

  it "saves an uploaded avatar" do
    visit settings_avatar_path
    attach_file file_fixture("avatar.svg"), make_visible: true do
      find(".dropzone").click
    end
    expect(page).to have_css(".dz-success")
    click_button "Save avatar"

    expect(page).to have_button("Remove avatar")
    expect(page).to have_current_path(settings_avatar_path)
    expect(user.reload.avatar).to be_attached
  end

  it "creates one API token when Create Token is double-clicked" do
    # Keep the first request running long enough for the second click to land.
    allow_any_instance_of(Settings::ApiTokensController).to receive(:create).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
      sleep 1
      original.call(*args)
    end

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

  # Turbo keeps a copy of each page it leaves and shows it again on Back, so the copy must not hold the token.
  it "doesn't show a created API token again after going back to the page" do
    visit settings_api_tokens_path
    fill_in "Name", with: "Laptop"
    check "api_token_guidance_acknowledged"
    click_button "Create Token"
    expect(page).to have_css("#created_api_token")

    click_link "Password"
    expect(page).to have_current_path(settings_password_path)
    page.go_back

    expect(page).to have_current_path(settings_api_tokens_path)
    expect(page).to have_button("Create Token")
    expect(page).to have_no_css("#created_api_token")
  end
end
