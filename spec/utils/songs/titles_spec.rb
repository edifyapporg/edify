require "rails_helper"

RSpec.describe ::Songs::Titles do
  subject(:resolved) { described_class.new(songs) }

  context "with hymn numbers, titles and lists" do
    let(:songs) do
      { "opening_hymn" => 85, "sacrament_hymn" => "#85", "closing_hymn" => "how firm a foundation",
        "musical_number" => "How Firm a Foundation", "prelude" => ["Air", " #85 "], "postlude" => nil }
    end

    it "stores numbers and whole hymn titles as the song form does, and other titles as given" do
      expect(resolved.error).to be_nil
      expect(resolved.titles).to eq(
        "opening_hymn" => ["How Firm a Foundation #85"],
        "sacrament_hymn" => ["How Firm a Foundation #85"],
        "closing_hymn" => ["How Firm a Foundation #85"],
        "musical_number" => ["How Firm a Foundation"],
        "prelude" => ["Air", "How Firm a Foundation #85"],
        "postlude" => []
      )
      expect(resolved.hymn_matches).to eq("How Firm a Foundation #85" => "one")
    end
  end

  context "with a congregational title that names no hymn" do
    let(:songs) { { closing_hymn: "Not a Hymn at All" } }

    it "stores it as given and notes that it matched none" do
      expect(resolved.titles).to eq("closing_hymn" => ["Not a Hymn at All"])
      expect(resolved.hymn_matches).to eq("Not a Hymn at All" => "none")
    end
  end

  {
    nil => "songs must name at least one of",
    {} => "songs must name at least one of",
    { "anthem" => 1 } => "songs can't include anthem.",
    { "opening_hymn" => 99_999 } => "opening_hymn: 99999 isn't a hymn number.",
    { "opening_hymn" => " " } => "opening_hymn can't include an empty title.",
    { "opening_hymn" => 1.5 } => "opening_hymn must be a hymn number, a title, a list of them, or null",
  }.each do |value, message|
    context "with #{value.inspect}" do
      let(:songs) { value }

      it "explains what's wrong" do
        expect(resolved.error).to start_with(message)
      end
    end
  end
end
