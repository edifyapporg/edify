require "rails_helper"

RSpec.describe MeetingPageHelper do
  def svg(html)
    Nokogiri::HTML.fragment(html).at_css("svg")
  end

  describe "#chevron_icon" do
    it "points the way it's asked, at the size given, hidden from screen readers" do
      left = svg(helper.chevron_icon(:left, size: 14))
      right = svg(helper.chevron_icon(:right, size: 12, weight: 2))

      expect(left.at_css("path")["d"]).to eq("M10 3L5 8l5 5")
      expect(right.at_css("path")["d"]).to eq("M6 3l5 5-5 5")
      expect(right.at_css("path")["stroke-width"]).to eq("2")
      expect([left["width"], right["width"]]).to eq(%w[14 12])
      expect(left["aria-hidden"]).to eq("true")
    end
  end

  describe "#dots_icon" do
    it "draws three dots in a column" do
      expect(svg(helper.dots_icon(size: 16)).css("circle").pluck("cy")).to eq(%w[3 8 13])
    end
  end

  describe "#drag_handle_icon" do
    it "draws six dots in two columns" do
      dots = svg(helper.drag_handle_icon).css("circle")

      expect(dots.size).to eq(6)
      expect(dots.pluck("cx").uniq).to eq(%w[4 8])
    end
  end
end
