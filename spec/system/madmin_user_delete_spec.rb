require "rails_helper"

# The admin area loads Turbo but not rails-ujs, so its Delete button must ask through Turbo's confirmation.
RSpec.describe "Deleting a user in the admin area", :js do
  let(:admin) { users(:admin) }
  let(:user) { users(:sunny_clerk) }

  before do
    login_as admin, scope: :user
    visit madmin_user_path(user)
  end

  it "keeps the user when the admin cancels the confirmation" do
    dismiss_confirm("Are you sure?") { click_button "Delete" }

    expect(page).to have_current_path(madmin_user_path(user))
    expect(User.exists?(user.id)).to be(true)
  end

  it "deletes the user when the admin confirms" do
    accept_confirm("Are you sure?") { click_button "Delete" }

    expect(page).to have_current_path(madmin_users_path)
    expect(User.exists?(user.id)).to be(false)
  end
end
