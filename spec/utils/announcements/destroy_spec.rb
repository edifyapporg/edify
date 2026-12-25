require "rails_helper"

RSpec.describe Announcements::Destroy do
  let(:user) { users(:admin) }
  let!(:announcement) { Announcement.create!(announcement_type: "fix", name: "Faster search", description: "Quick.") }

  def destroy(dry_run: false, name: "faster search")
    described_class.call(user: user, name: name, dry_run: dry_run, via: "mcp", client: "api_token:1")
  end

  it "previews the whole entry without deleting it" do
    result = nil
    expect { result = destroy(dry_run: true) }.not_to change(Announcement, :count)

    before = { announcement_type: "fix", name: "Faster search", description: "Quick.",
               published_at: announcement.published_at.iso8601 }
    expect(result.body).to eq(
      dry_run: true, announcement: nil,
      changes: [{ action: "destroy", record: "announcement", before: before, after: nil }]
    )
  end

  it "deletes and logs only that entry" do
    other = Announcement.create!(name: "Faster search page", description: "Quick.")
    allow(Rails.logger).to receive(:info)
    destroy

    expect(Announcement.all).to eq([other])
    expect(Rails.logger).to have_received(:info)
      .with("[write] via=mcp client=api_token:1 user_id=#{user.id} action=destroy announcement_id=#{announcement.id}")
  end

  it "refuses to delete an entry already gone" do
    destroy
    expect(destroy.to_h).to include(code: :not_found, error: start_with("What's New has no announcement named"))
  end

  it "refuses a name two entries have, rather than guess" do
    Announcement.create!(name: "Faster Search", description: "Another.")
    expect { expect(destroy.error).to start_with("What's New has 2 announcements") }.not_to change(Announcement, :count)
  end
end
