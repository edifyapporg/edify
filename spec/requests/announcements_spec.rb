require "rails_helper"

RSpec.describe "What's New page" do
  around { |example| travel_to(Time.zone.local(2027, 1, 5)) { example.run } }

  it "lists recent entries, with the year on last year's, and not old ones" do
    Announcement.create!(name: "This year", description: "Text.", published_at: Time.zone.local(2027, 1, 2))
    Announcement.create!(name: "Last year", description: "Text.", published_at: Time.zone.local(2026, 12, 23))
    Announcement.create!(name: "Long ago", description: "Text.", published_at: Time.zone.local(2026, 3, 8))

    get "/announcements"

    dates = response.parsed_body.css(".announcement a").map { it.text.squish }
    expect(dates).to eq(["Jan 02", "Dec 23, 2026"])
    expect(response.body).not_to include("Long ago")
  end

  it "says more is coming when every entry is old" do
    Announcement.create!(name: "Long ago", description: "Text.", published_at: Time.zone.local(2026, 3, 8))
    get "/announcements"
    expect(response.body).to include("Exciting stuff coming very soon!")
  end
end
