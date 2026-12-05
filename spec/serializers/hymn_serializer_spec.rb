require "rails_helper"

RSpec.describe ::HymnSerializer do
  it "gives number, title and song title" do
    hymn = ::Edify::Hymns::Hymn.new(number: 85, title: "How Firm a Foundation")

    expect(described_class.call(hymn)).to eq(number: 85, title: "How Firm a Foundation",
                                             song_title: "How Firm a Foundation #85")
  end
end
