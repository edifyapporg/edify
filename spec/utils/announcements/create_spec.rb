require "rails_helper"

RSpec.describe ::Announcements::Create do
  let(:user) { users(:admin) }

  def create(dry_run:, name: "  Plan with Claude ", description: "Connect Claude.\n\nIt helps.  \n", type: "new")
    described_class.call(user: user, announcement_type: type, name: name, description: description,
                         dry_run: dry_run, via: "mcp", client: "api_token:1")
  end

  it "previews the announcement without saving it" do
    freeze_time do
      result = nil
      expect { result = create(dry_run: true) }.not_to change(::Announcement, :count)

      after = { announcement_type: "new", name: "Plan with Claude", description: "Connect Claude.\n\nIt helps.",
                published_at: Time.current.iso8601 }
      expect(result.body).to eq(
        dry_run: true, announcement: after,
        changes: [{ action: "create", record: "announcement", before: nil, after: after }]
      )
    end
  end

  it "saves and logs the announcement with dry_run false" do
    allow(::Rails.logger).to receive(:info)

    expect { create(dry_run: false) }.to change(::Announcement, :count).by(1)
    announcement = ::Announcement.last
    expect(announcement).to have_attributes(announcement_type: "new", name: "Plan with Claude")
    expect(::Rails.logger).to have_received(:info)
      .with("[write] via=mcp client=api_token:1 user_id=#{user.id} action=create announcement_id=#{announcement.id}")
  end

  it "refuses a name already on the page, ignoring case" do
    ::Announcement.create!(name: "plan with claude", description: "Earlier.")

    result = nil
    expect { result = create(dry_run: false) }.not_to change(::Announcement, :count)
    expect(result.error).to start_with("What's New already has an announcement named Plan with Claude")
    expect(result.error).to include("update_announcement")
  end

  it "refuses an unknown type" do
    expect(create(dry_run: true, type: "news").error).to eq("Announcement type is not included in the list")
  end

  it "refuses a blank description" do
    expect(create(dry_run: true, description: "  ").error).to eq("Description can't be blank")
  end
end
