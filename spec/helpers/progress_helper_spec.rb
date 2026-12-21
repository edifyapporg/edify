require "rails_helper"

RSpec.describe ProgressHelper, type: :helper do
  describe "#progress_cell" do
    subject(:cell) { Nokogiri::HTML.fragment(helper.progress_cell(progress, "Music", **options)) }

    let(:options) { {} }

    context "when the progress is done" do
      let(:progress) { Meeting::Progress.counted(3, 3) }

      it "shows the done icon and the label in muted text, without the fraction" do
        expect(cell.at_css("[role=img]")["aria-label"]).to eq("Done")
        expect(cell.at_css("span")["class"]).to include("text-body-secondary")
        expect(cell.text).to eq("Music")
      end
    end

    context "when the progress needs attention" do
      let(:progress) { Meeting::Progress.counted(2, 3) }

      it "shows the warning icon and the fraction in bold" do
        expect(cell.at_css("[role=img]")["aria-label"]).to eq("Needs attention")
        expect(cell.at_css("span")["class"]).to include("text-body")
        expect(cell.at_css("strong").text).to eq("2/3")
        expect(cell.text).to eq("Music 2/3")
      end
    end

    context "when the progress needs attention and has no fraction, like the scheduler" do
      let(:progress) { Meeting::Progress.needs_attention }
      let(:options) { { emphasis: "Unassigned" } }

      it { expect(cell.text).to eq("Music Unassigned") }
    end

    context "when the progress is not applicable" do
      let(:progress) { Meeting::Progress.not_applicable }

      it "shows the dash icon with its text alternative" do
        expect(cell.at_css("[role=img]")["aria-label"]).to eq("Not applicable")
        expect(cell.css("strong")).to be_empty
      end
    end

    context "when there is no progress" do
      let(:progress) { nil }

      it { expect(cell.to_html).to be_empty }
    end
  end

  describe "#progress_icon" do
    def icon(state)
      Nokogiri::HTML.fragment(helper.progress_icon(state)).at_css("[role=img]")
    end

    it "draws each state with Bootstrap Icons, hiding the glyphs behind the state's name" do
      expect(icon(:done).css("i").pluck("class")).to eq(["bi bi-check-circle text-success"])
      expect(icon(:needs_attention).css("i").map { it["class"][/bi-[a-z-]+/] }).to eq(%w[bi-circle-fill bi-exclamation])
      expect(icon(:not_applicable).css("i").pluck("class")).to eq(["bi bi-dash text-secondary"])
      expect(icon(:done).css("i").pluck("aria-hidden")).to all(eq("true"))
    end

    it "refuses an unknown state" do
      expect { helper.progress_icon(:unknown) }.to raise_error(ArgumentError)
    end
  end
end
