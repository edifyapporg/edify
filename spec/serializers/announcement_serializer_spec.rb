require "rails_helper"

RSpec.describe ::AnnouncementSerializer do
  it "gives type, name, description and publication time" do
    announcement = ::Announcement.new(announcement_type: "fix", name: "Faster search", description: "It's quicker.",
                                      published_at: Time.zone.parse("2026-12-20 10:00"))
    expect(described_class.call(announcement)).to eq(
      announcement_type: "fix", name: "Faster search", description: "It's quicker.",
      published_at: Time.zone.parse("2026-12-20 10:00").iso8601
    )
  end
end
