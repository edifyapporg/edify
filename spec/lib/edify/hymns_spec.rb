require "rails_helper"
require "edify/hymns"

describe ::Edify::Hymns do
  let(:raw_lines) { ::Rails.root.join("lib/edify/db/hymns.txt").readlines(chomp: true) }
  let(:database) { described_class.database }
  let(:numbers) { database.map(&:first) }

  describe "hymns.txt" do
    it "has a tab-separated title and number on every line" do
      expect(raw_lines).to all(match(/\A[^\t]+\t\d+\z/))
    end

    # A song's history is found by its title, so a hymn spelled both ways would look like two songs.
    it "has only straight apostrophes and quotation marks" do
      expect(raw_lines.grep(/[‘’“”]/)).to be_empty
    end

    it "has no duplicate hymn numbers" do
      duplicates = numbers.tally.select { |_number, count| count > 1 }.keys
      expect(duplicates).to be_empty
    end
  end

  describe ".database" do
    it "contains one entry per line in hymns.txt" do
      expect(database.size).to eq(raw_lines.size)
    end

    it "is sorted by hymn number" do
      expect(numbers).to eq(numbers.sort)
    end

    it "has a positive integer number and a non-blank title for every entry" do
      database.each do |number, title|
        expect(number).to be_a(::Integer).and(be_positive)
        expect(title).to be_present
      end
    end

    it "includes a hymn from the original hymnbook" do
      expect(database).to include([1, "The Morning Breaks"])
    end

    it "includes a hymn from Hymns—For Home and Church" do
      expect(database).to include([1072, "When I Survey the Wondrous Cross"])
    end
  end

  describe ".song_title" do
    it "gives a hymn's title as the song form stores it" do
      expect(described_class.song_title(1)).to eq("The Morning Breaks #1")
      expect(described_class.song_title(1072)).to eq("When I Survey the Wondrous Cross #1072")
    end

    it "gives nil for a number that isn't a hymn" do
      expect(described_class.song_title(0)).to be_nil
      expect(described_class.song_title(9999)).to be_nil
    end
  end

  describe ".search" do
    def search(query, limit: 10_000)
      described_class.search(query, limit: limit).map(&:number)
    end

    it "lists every hymn in number order without a query" do
      expect(search(nil)).to eq(numbers)
      expect(search("")).to eq(numbers)
    end

    it "stops at the limit" do
      expect(search(nil, limit: 3)).to eq(numbers.first(3))
    end

    it "takes a limit too large for a machine integer" do
      expect(search(nil, limit: 10**30)).to eq(numbers)
    end

    it "finds a hymn by its number, with or without #" do
      expect(search("85")).to eq([85])
      expect(search("#85")).to eq([85])
      expect(search(" 85 ")).to eq([85])
    end

    it "finds a hymn by its title as Edify stores it, with its number" do
      expect(search("Come, Follow Me #116")).to eq([116])
      expect(search("An Angel from on High #328")).to eq([328])
      expect(search("firm #85")).to eq([85])
    end

    it "finds nothing when the title's words and number belong to different hymns" do
      expect(search("Come, Follow Me #85")).to eq([])
    end

    it "finds nothing for a number that isn't a hymn" do
      expect(search("9999")).to eq([])
    end

    it "finds titles containing every word, in any order, ignoring case and punctuation" do
      expect(search("FOUNDATION firm")).to eq([85])
      expect(search("lord i would follow")).to eq([220])
      expect(search("abide with me")).to eq([165, 166])
    end

    it "ignores apostrophes, straight or curly" do
      expect(search("cant count")).to eq([1029])
      expect(search("can't count")).to eq([1029])
      expect(search("its joyful")).to eq([1067])
    end

    it "matches the start of a word" do
      expect(search("foundat")).to eq([85])
    end

    it "finds every number a title has" do
      expect(search("an angel from on high")).to eq([13, 328])
    end

    it "finds nothing when one word is missing, or for punctuation alone" do
      expect(search("firm zebra")).to eq([])
      expect(search("#")).to eq([])
    end

    it "gives each hymn's number, title and song title" do
      hymn = described_class.search("85", limit: 1).first
      expect(hymn).to have_attributes(number: 85, title: "How Firm a Foundation",
                                      song_title: "How Firm a Foundation #85")
    end
  end

  describe ".titled" do
    def titled(title)
      described_class.titled(title).map(&:number)
    end

    it "finds the hymn with the whole title, ignoring case, spacing and punctuation" do
      expect(titled("How Firm a Foundation")).to eq([85])
      expect(titled("  how firm a  FOUNDATION ")).to eq([85])
      expect(titled("Lord I Would Follow Thee")).to eq([220])
      expect(titled("I Cant Count Them All")).to eq([1029])
    end

    it "finds every hymn sharing a title" do
      expect(titled("An Angel from on High")).to eq([13, 328])
    end

    it "finds only the hymn numbered as given, as the song form stores it" do
      expect(titled("How Firm a Foundation #85")).to eq([85])
      expect(titled("An Angel from on High #328")).to eq([328])
      expect(titled("How Firm a Foundation #86")).to eq([])
    end

    it "finds nothing for part of a title, or a title with more to it" do
      expect(titled("How Firm")).to eq([])
      expect(titled("How Firm a Foundation (arr. Wilberg)")).to eq([])
      expect(titled("")).to eq([])
    end
  end

  describe ".datalist" do
    let(:datalist) { described_class.datalist }

    it "renders one option per hymn" do
      expect(datalist.scan("<option").size).to eq(database.size)
    end

    it "formats each option value as title and number" do
      expect(datalist).to include('<option value="The Morning Breaks #1">')
    end

    it "escapes titles for HTML" do
      expect(datalist).to include('<option value="It&#39;s Joyful to Live the Gospel #1067">')
    end

    it "is html safe" do
      expect(datalist).to be_html_safe
    end
  end
end
