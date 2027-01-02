require "rails_helper"

describe "The footer", type: :system do
  it "gives the years from Edify's first to the current one" do
    travel_to Time.zone.local(2031, 6, 1, 12) do
      visit root_path

      expect(page).to have_css("footer", text: "© 2022–2031")
    end
  end
end
