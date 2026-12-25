require "rails_helper"

RSpec.describe "Changing a user's email address" do
  let(:user) { users(:sunny_bishopric) }
  let!(:old_email) { user.email }
  let(:new_email) { "new-address@example.com" }

  before do
    ActionMailer::Base.deliveries.clear
    login_as user, scope: :user
  end

  def change_email(email: new_email, current_password: "password")
    put user_registration_path, params: { user: { email: email, current_password: current_password } }
  end

  def deliveries_to(address)
    ActionMailer::Base.deliveries.select { |mail| mail.to.include?(address) }
  end

  def confirmation_link
    deliveries_to(new_email).first.body.encoded[%r{http://[^"]+/users/confirmation\?confirmation_token=[^"]+}]
  end

  context "with the right password" do
    before { change_email }

    it "keeps the current address until the new one is confirmed" do
      expect(user.reload.email).to eq(old_email)
      expect(user.unconfirmed_email).to eq(new_email)
      expect(response).to redirect_to(settings_password_path)
      expect(flash[:notice]).to include("We sent a confirmation link to your new email address")
    end

    it "sends a confirmation link to the new address and a notice to the old one" do
      expect(deliveries_to(new_email).map(&:subject)).to eq(["Confirmation instructions"])
      expect(deliveries_to(new_email).first.body.encoded).to include("Confirm my new email address")
      expect(deliveries_to(old_email).map(&:subject)).to eq(["Email Changed"])
      expect(deliveries_to(old_email).first.body.encoded).to include(new_email, "you still sign in with this")
    end

    it "shows the pending change in settings" do
      get settings_password_path
      expect(response.parsed_body.at_css("#pending_email_change").text).to include("Waiting for you to confirm #{new_email}")
    end

    it "makes the change when the link is opened" do
      logout(:user)
      get confirmation_link

      expect(user.reload.email).to eq(new_email)
      expect(user.unconfirmed_email).to be_nil
    end
  end

  context "with a wrong password" do
    before { change_email(current_password: "wrong") }

    it "changes nothing and sends nothing" do
      expect(user.reload.email).to eq(old_email)
      expect(user.unconfirmed_email).to be_nil
      expect(ActionMailer::Base.deliveries).to be_empty
      expect(flash[:notice]).to include("Current password is invalid")
    end
  end

  context "without a password" do
    before { change_email(current_password: "") }

    it "changes nothing" do
      expect(user.reload.unconfirmed_email).to be_nil
      expect(flash[:notice]).to include("Current password can't be blank")
    end
  end

  context "with an address another account uses" do
    before { change_email(email: users(:sunny_clerk).email) }

    it "refuses it before sending anything" do
      expect(user.reload.unconfirmed_email).to be_nil
      expect(ActionMailer::Base.deliveries).to be_empty
      expect(flash[:notice]).to include("Email has already been taken")
    end
  end

  it "no longer accepts an email through the settings form" do
    put settings_update_path, params: { user: { email: new_email, notification_preference_email: "0" } },
                              headers: { "HTTP_REFERER" => "http://www.example.com/settings/preferences" }

    expect(user.reload.notification_preference_email).to be(false)
    expect(user.email).to eq(old_email)
    expect(user.unconfirmed_email).to be_nil
  end

  describe "cancelling a pending change" do
    let!(:link) do
      change_email
      confirmation_link
    end

    before { put settings_cancel_email_change_path }

    it "drops the new address" do
      expect(user.reload.unconfirmed_email).to be_nil
      expect(response).to redirect_to(settings_password_path)
      expect(flash[:notice]).to include("The email change was cancelled")
    end

    it "stops the confirmation link from working" do
      logout(:user)
      get link

      expect(user.reload.email).to eq(old_email)
    end
  end

  it "still signs in with the current address while a change is pending" do
    change_email
    logout(:user)
    post user_session_path, params: { user: { email: old_email, password: "password" } }

    get settings_preferences_path
    expect(response).to be_successful
  end
end
