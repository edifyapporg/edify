require "rails_helper"

# Turbo prefetches a link's page when the pointer rests on it. Opening the notifications or announcements page marks
# them read, so the navbar links to those pages must not be prefetched, or hovering would mark them read unseen.
RSpec.describe "Navbar prefetching", :js do
  let(:user) { users(:sunny_clerk) }
  # Long enough for Turbo's hover delay and the prefetch request to finish.
  let(:prefetch_wait) { 1.second }

  before { login_as user, scope: :user }

  it "leaves notifications unread when the pointer rests on the notifications link" do
    NewUserNotification.with(user: user).deliver(user)
    visit meetings_path

    find("nav.navbar a[href='#{notifications_path}']").hover
    sleep prefetch_wait

    expect(user.notifications.unread.count).to eq(1)
  end

  it "leaves announcements unread when the pointer rests on the What's New link" do
    Announcement.create!(name: "New feature", description: "Details", published_at: 1.day.ago)
    user.update!(announcements_last_read_at: 2.days.ago)
    visit meetings_path

    find("nav.navbar a", text: "What's New").hover
    sleep prefetch_wait

    expect(user.reload.announcements_last_read_at).to be < 1.day.ago
  end
end
