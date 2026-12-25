require "rails_helper"

RSpec.describe AnnouncementsHelper do
  describe "#announcement_date" do
    around { |example| travel_to(Time.zone.local(2027, 1, 5)) { example.run } }

    it "leaves out this year, and gives any other" do
      expect(helper.announcement_date(Time.zone.local(2027, 1, 2))).to eq("Jan 02")
      expect(helper.announcement_date(Time.zone.local(2026, 12, 23))).to eq("Dec 23, 2026")
    end
  end

  describe "#unread_announcements" do
    let(:user) { users(:sunny_bishopric) }

    def announce(published_at)
      Announcement.create!(name: "News", description: "Text.", published_at: published_at)
    end

    it "highlights an entry published since the user last looked" do
      announce(1.day.ago)
      expect(helper.unread_announcements(user)).to eq("unread-announcements")

      user.update!(announcements_last_read_at: 2.days.ago)
      expect(helper.unread_announcements(user)).to eq("unread-announcements")

      user.update!(announcements_last_read_at: Time.current)
      expect(helper.unread_announcements(user)).to be_nil
    end

    it "highlights a recent entry for a visitor who isn't signed in" do
      announce(1.day.ago)
      expect(helper.unread_announcements(nil)).to eq("unread-announcements")
    end

    it "highlights nothing when every entry is too old for the page" do
      announce(7.months.ago)
      expect(helper.unread_announcements(user)).to be_nil
      expect(helper.unread_announcements(nil)).to be_nil
    end
  end
end
