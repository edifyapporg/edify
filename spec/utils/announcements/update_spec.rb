require "rails_helper"

RSpec.describe Announcements::Update do
  let(:user) { users(:admin) }
  let(:published_at) { Time.zone.local(2026, 12, 1, 9) }
  let!(:announcement) do
    Announcement.create!(announcement_type: "new", name: "Plan with Claud", description: "Connect it.", published_at: published_at)
  end

  def update(dry_run: false, name: "Plan with Claud", **fields)
    described_class.call(user: user, name: name, dry_run: dry_run, via: "mcp", client: "api_token:1", **fields)
  end

  it "previews the change without saving it" do
    result = update(dry_run: true, new_name: " Plan with  Claude ")

    before = { announcement_type: "new", name: "Plan with Claud", description: "Connect it.", published_at: published_at.iso8601 }
    after = before.merge(name: "Plan with Claude")
    expect(result.body).to eq(
      dry_run: true, announcement: after,
      changes: [{ action: "update", record: "announcement", before: before, after: after }]
    )
    expect(announcement.reload.name).to eq("Plan with Claud")
  end

  it "saves and logs only the fields given, finding the entry whatever the name's case" do
    allow(Rails.logger).to receive(:info)
    update(name: " plan WITH claud", description: "Connect Claude.\n", announcement_type: "update")

    expect(announcement.reload).to have_attributes(
      name: "Plan with Claud", description: "Connect Claude.", announcement_type: "update", published_at: published_at
    )
    expect(Rails.logger).to have_received(:info)
      .with("[write] via=mcp client=api_token:1 user_id=#{user.id} action=update announcement_id=#{announcement.id}")
  end

  it "doesn't mark the page unread for a user who has read it" do
    user.update!(announcements_last_read_at: published_at + 1.day)
    unread = -> { ApplicationController.helpers.unread_announcements(user) }

    expect { update(description: "Connect Claude.") }.not_to change(&unread).from(nil)
  end

  it "changes nothing when the entry already reads that way" do
    expect(update(new_name: "Plan with Claud").body).to include(changes: [])
    expect(update.body).to include(changes: [])
  end

  it "allows changing only the case of the name" do
    update(new_name: "Plan With Claud")
    expect(announcement.reload.name).to eq("Plan With Claud")
  end

  it "refuses another entry's name, ignoring case" do
    Announcement.create!(name: "Faster search", description: "Quick.")
    expect(update(new_name: "faster Search").error).to start_with("What's New already has another announcement named")
    expect(announcement.reload.name).to eq("Plan with Claud")
  end

  it "refuses a blank name" do
    expect(update(new_name: "  ").error).to eq("Name can't be blank")
  end

  it "refuses a name no entry has" do
    expect(update(name: "Nothing").to_h).to include(code: :not_found, error: start_with("What's New has no announcement"))
  end

  it "refuses a name two entries have, rather than guess" do
    Announcement.create!(name: "plan with claud ", description: "Another.")
    expect(update(description: "Changed.").error).to start_with("What's New has 2 announcements named Plan with Claud")
    expect(Announcement.where(description: "Changed.")).to be_empty
  end
end
