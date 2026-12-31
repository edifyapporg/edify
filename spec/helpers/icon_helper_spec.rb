require "rails_helper"

RSpec.describe IconHelper do
  describe "#bootstrap_icon" do
    it "draws the icon, hidden from screen readers" do
      expect(helper.bootstrap_icon("trash")).to eq('<i class="bi bi-trash" aria-hidden="true"></i>')
    end

    it "adds classes and other attributes to the icon" do
      expect(helper.bootstrap_icon("circle", "text-success", style: "color:red"))
        .to eq('<i class="bi bi-circle text-success" aria-hidden="true" style="color:red"></i>')
    end

    it "puts text after the icon, escaped, with a space between them" do
      expect(helper.bootstrap_icon("plus-lg", text: "Add <b>"))
        .to eq('<i class="bi bi-plus-lg" aria-hidden="true"></i> Add &lt;b&gt;')
    end
  end

  # A name that Bootstrap Icons doesn't have shows nothing, with no error.
  it "uses only icons that Bootstrap Icons has" do
    known = JSON.parse(Rails.root.join("node_modules/bootstrap-icons/font/bootstrap-icons.json").read)
    source = Rails.root.glob("app/{helpers,views,javascript}/**/*.{rb,erb,js}").map(&:read).join("\n")
    used = source.scan(/bootstrap_icon\("([a-z0-9-]+)"|\bbi-([a-z0-9-]+)/).flatten.compact.uniq

    expect(used).to include("trash", "clipboard-check")
    expect(used - known.keys).to be_empty
  end
end
