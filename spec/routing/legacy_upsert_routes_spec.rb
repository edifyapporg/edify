require "rails_helper"

# The JSON upsert actions served a scraper that has been retired. Writes go through /api/v1 instead.
RSpec.describe "Legacy upsert routes" do
  it "no longer routes the meeting upsert" do
    expect(post: "/meetings/upsert").not_to be_routable
  end

  it "no longer routes the talk upsert" do
    expect(post: "/meetings/1/talks/upsert").not_to be_routable
  end

  it "no longer routes the member upsert" do
    expect(post: "/members/upsert").not_to be_routable
  end
end
