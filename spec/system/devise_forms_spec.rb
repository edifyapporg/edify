require "rails_helper"

# Turbo submits Devise's forms. It shows a re-rendered form only when the response has an error status, so each form is
# checked both ways: errors come back on the form, and success lands where it did before.
describe "Devise forms submitted through Turbo", :js do
  let(:user) { users(:sunny_bishopric) }

  it "leaves every form to Turbo" do
    token = user.send(:set_reset_password_token)

    [new_user_session_path, new_user_registration_path, new_user_password_path,
     edit_user_password_path(reset_password_token: token), new_user_confirmation_path].each do |path|
      visit path
      expect(page).to have_css("form input[type=submit]")
      expect(page).to have_no_css("[data-turbo='false']")
    end
  end

  describe "signing in" do
    it "shows an error for a wrong password" do
      visit new_user_session_path
      fill_in "Email address", with: user.email
      fill_in "Password", with: "wrong"
      click_button "Log in"

      expect(page).to have_text("Invalid email or password.")
      expect(page).to have_current_path(new_user_session_path)
      expect(page).to have_field("Email address", with: user.email)
    end

    it "signs in with the right password" do
      visit new_user_session_path
      fill_in "Email address", with: user.email
      fill_in "Password", with: "password"
      click_button "Log in"

      expect(page).to have_text("Signed in successfully.")
      expect(page).to have_current_path(root_path)
    end

    it "turns the button off while the request runs" do
      allow_any_instance_of(Users::SessionsController).to receive(:create).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
        sleep 1
        original.call(*args)
      end

      visit new_user_session_path
      fill_in "Email address", with: user.email
      fill_in "Password", with: "password"
      click_button "Log in"

      expect(page).to have_button("Log in", disabled: true)
      expect(page).to have_text("Signed in successfully.")
    end
  end

  describe "signing up" do
    it "shows the errors for a form that isn't filled in" do
      visit new_user_registration_path

      expect { click_button "Sign up" }.not_to change(User, :count)

      expect(page).to have_text("Email can't be blank")
      expect(page).to have_text("First name can't be blank")
    end

    it "creates the account" do
      visit new_user_registration_path
      fill_in "Full name", with: "Brand New User"
      fill_in "Email address", with: "newuser@example.com"
      fill_in "Password", with: "password"
      fill_in "Confirm password", with: "password"
      click_button "Sign up"

      expect(page).to have_text("A message with a confirmation link has been sent to your email address")
      expect(page).to have_current_path(root_path)
      expect(User.find_by(email: "newuser@example.com")).to be_present
    end
  end

  describe "asking for a password reset email" do
    it "shows an error for an unknown address" do
      visit new_user_password_path
      fill_in "Email address", with: "nobody@example.com"
      click_button "Send password reset email"

      expect(page).to have_text("Email not found")
    end

    it "sends the email" do
      visit new_user_password_path
      fill_in "Email address", with: user.email
      click_button "Send password reset email"

      expect(page).to have_text("You will receive an email with instructions on how to reset your password")
      expect(page).to have_current_path(new_user_session_path)
    end
  end

  describe "resetting a password from the email" do
    let(:token) { user.send(:set_reset_password_token) }

    it "shows an error when the passwords don't match" do
      visit edit_user_password_path(reset_password_token: token)
      fill_in "Password", with: "a-new-password-123"
      fill_in "Confirm Password", with: "something-else-456"
      click_button "Change my password"

      expect(page).to have_text("Password confirmation doesn't match Password")
    end

    it "changes the password and signs in" do
      visit edit_user_password_path(reset_password_token: token)
      fill_in "Password", with: "a-new-password-123"
      fill_in "Confirm Password", with: "a-new-password-123"
      click_button "Change my password"

      expect(page).to have_text("Your password has been changed successfully.")
      expect(page).to have_current_path(root_path)
      expect(user.reload.valid_password?("a-new-password-123")).to be(true)
    end
  end

  describe "resending confirmation instructions" do
    it "shows an error for an address that is already confirmed" do
      visit new_user_confirmation_path
      fill_in "Email", with: user.email
      click_button "Resend confirmation instructions"

      expect(page).to have_text("Email was already confirmed")
    end

    it "sends the email to an unconfirmed address" do
      user.update_columns(confirmed_at: nil)

      visit new_user_confirmation_path
      fill_in "Email", with: user.email
      click_button "Resend confirmation instructions"

      expect(page).to have_text("You will receive an email with instructions for how to confirm your email address")
      expect(page).to have_current_path(new_user_session_path)
    end
  end
end
