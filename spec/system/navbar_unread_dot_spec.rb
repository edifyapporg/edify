require "rails_helper"

RSpec.describe "Navbar unread dot", :js do
  let(:user) { users(:sunny_clerk) }

  before { login_as user, scope: :user }

  # In the line of text, the dot once wrapped below the bell in Chrome, which made the link taller.
  it "marks unread notifications without changing the size of the bell's link" do
    visit meetings_path
    expect(page).to have_css("nav.navbar .bi-bell")
    expect(page).to have_no_css("nav.navbar .unread-notifications")
    size_without_dot = bell_link_size

    NewUserNotification.with(user: user).deliver(user)
    visit meetings_path

    expect(page).to have_css("nav.navbar .unread-notifications .bi-bell")
    expect(bell_link_size).to eq(size_without_dot)
  end

  def bell_link_size
    find("nav.navbar a[href='#{notifications_path}']").rect.values_at("width", "height")
  end
end
