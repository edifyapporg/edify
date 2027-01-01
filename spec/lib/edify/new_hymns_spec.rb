require "rails_helper"

describe ::Edify::NewHymns do
  subject(:new_hymns) { described_class.new(page: page, known: known, reported: reported) }

  let(:page) { file_fixture("hymns_for_home_and_church.html").read }
  let(:known) { "The Morning Breaks\t1\nCome, Thou Fount of Every Blessing\t1001\n" }
  let(:reported) { [] }

  describe "#hymns" do
    it "gives the page's hymns that Edify doesn't have, with straight apostrophes" do
      expect(new_hymns.hymns).to eq(1077 => "God's Armor", 1201 => "Hail the Day That Sees Him Rise")
    end

    context "when an issue already lists one of them" do
      let(:reported) { ["Add these:\r\n\r\n```\r\nGod's Armor\t1077\r\n```\r\n"] }

      it "leaves it out" do
        expect(new_hymns.hymns).to eq(1201 => "Hail the Day That Sees Him Rise")
      end
    end

    context "when the page is missing a hymn Edify has" do
      let(:known) { "Come, Thou Fount of Every Blessing\t1001\nSeek Peace\t1078\n" }

      it "raises an error naming it" do
        expect { new_hymns.hymns }.to raise_error(described_class::UnexpectedPageError, /missing 1 of the 2.*1078/)
      end
    end

    context "when the page has no hymns" do
      let(:page) { "<html><body>Access denied</body></html>" }

      it "raises an error" do
        expect { new_hymns.hymns }.to raise_error(described_class::UnexpectedPageError)
      end
    end
  end

  describe "#issue_body" do
    it "lists the new hymns as lines of hymns.txt" do
      expect(new_hymns.issue_body).to include("```\nGod's Armor\t1077\nHail the Day That Sees Him Rise\t1201\n```")
    end

    it "is read back as already reported" do
      later = described_class.new(page: page, known: known, reported: [new_hymns.issue_body])
      expect(later.issue_body).to be_nil
    end

    context "when Edify has every hymn on the page" do
      let(:known) { "Come, Thou Fount of Every Blessing\t1001\nGod's Armor\t1077\nHail the Day That Sees Him Rise\t1201\n" }

      it "is nil" do
        expect(new_hymns.issue_body).to be_nil
      end
    end
  end
end
