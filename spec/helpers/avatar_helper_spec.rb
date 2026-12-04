require "rails_helper"

RSpec.describe AvatarHelper do
  let(:user) { users(:sunny_bishopric) }

  describe "#avatar_path" do
    it "falls back to Gravatar without an avatar" do
      expect(helper.avatar_path(user)).to start_with("https://secure.gravatar.com/avatar/")
    end

    # Resizing needs libvips. CI installs it; a local run without it skips this example instead of failing.
    it "resizes an uploaded avatar to a square" do
      skip "libvips isn't installed" if ActiveStorage.variant_transformer.nil? && ENV["CI"].blank?

      user.avatar.attach(fixture_file_upload("avatar.png", "image/png"))

      variant = helper.avatar_path(user, size: 120).processed
      image = ::Vips::Image.new_from_buffer(variant.download, "")
      expect([image.width, image.height]).to eq([120, 120])
    end
  end
end
