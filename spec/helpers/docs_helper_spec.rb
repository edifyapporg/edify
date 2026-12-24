require "rails_helper"

RSpec.describe DocsHelper do
  describe "#docs_url" do
    it "returns the help site's home page with no path" do
      expect(helper.docs_url).to eq("https://docs.edifyapp.org/")
    end

    it "returns a page on the help site, ending in a slash" do
      expect(helper.docs_url("getting-started/importing-members"))
        .to eq("https://docs.edifyapp.org/getting-started/importing-members/")
    end

    it "accepts a path with leading and trailing slashes" do
      expect(helper.docs_url("/getting-started/")).to eq("https://docs.edifyapp.org/getting-started/")
    end
  end

  describe "#link_to_docs" do
    it "links to the page in a new tab" do
      link = Capybara.string(helper.link_to_docs("Help", "getting-started")).find("a")

      expect(link[:href]).to eq("https://docs.edifyapp.org/getting-started/")
      expect(link[:target]).to eq("_blank")
      expect(link[:rel]).to eq("noopener")
      expect(link.text).to eq("Help")
    end
  end
end
