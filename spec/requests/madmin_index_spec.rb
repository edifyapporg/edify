require "rails_helper"

# Since Madmin 2, an index page shows only a few default columns unless a resource marks an attribute index: true.
RSpec.describe "Madmin index pages" do
  before { login_as users(:admin), scope: :user }

  {
    "/madmin/access_requests" => ["User", "Unit", "Approved role", "Approved at", "Rejected at"],
    "/madmin/announcements" => ["Name", "Announcement type", "Published at"],
    "/madmin/import_jobs" => ["Unit", "Owner", "Status", "Row count", "Succeeded count", "Failed count"],
    "/madmin/meetings" => ["Date", "Meeting type", "Unit"],
    "/madmin/members" => ["Name", "Gender", "Birth year", "Unit", "Synced on"],
    "/madmin/notes" => ["Member", "Date"],
    "/madmin/talks" => ["Meeting", "Speaker name", "Purpose", "Topic"],
    "/madmin/units" => ["Name", "First synced on", "Last synced on"],
    "/madmin/users" => ["Email", "First name", "Last name", "Role", "Unit"],
    "/madmin/active_storage/attachments" => ["Name", "Record", "Blob"],
    "/madmin/active_storage/blobs" => ["Filename", "Content type", "Byte size"],
  }.each do |path, columns|
    it "shows #{columns.join(', ')} on #{path}" do
      get path

      expect(response).to have_http_status(:ok)
      headers = response.parsed_body.css("thead th").map { |th| th.text.squish }
      expect(headers).to include(*columns)
    end
  end

  it "names a talk's meeting by its date and type" do
    get "/madmin/talks"

    meeting = talks(:talk_1).meeting
    expect(response.body).to include("#{meeting.date} #{meeting.meeting_type.humanize}")
  end
end
