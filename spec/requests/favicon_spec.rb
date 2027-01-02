require "rails_helper"

# The icons linked in shared/_head, for browser tabs, bookmarks and home screens.
RSpec.describe "Favicon" do
  it "links only to icons that exist and aren't empty" do
    get root_path

    links = response.parsed_body.css("link[rel='icon'], link[rel='apple-touch-icon']").pluck("href")
    expect(links).to eq(["/favicon.ico", "/icon.png", "/apple-touch-icon.png"])
    expect(links.map { Rails.public_path.join(it.delete_prefix("/")).size }).to all(be_positive)
  end
end
