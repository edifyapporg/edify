require "rails_helper"

RSpec.describe Devise::Mailer do
  def body_for(user)
    described_class.confirmation_instructions(user, "token").body.encoded.squish
  end

  let(:about_edify) { "Edify helps a ward's leaders plan sacrament meeting speakers and music" }

  it "tells a new user what Edify is" do
    user = User.new(name: "Brand New", email: "newuser@example.com")
    expect(body_for(user)).to include(about_edify, "Confirm my account")
  end

  it "doesn't tell a user who is only changing addresses" do
    user = users(:sunny_bishopric)
    user.unconfirmed_email = "changed@example.com"
    expect(body_for(user)).not_to include(about_edify)
  end
end
