require "rails_helper"

describe "The logo in the navigation bar", :js, type: :system do
  it "loads and links to the home page" do
    visit new_user_session_path

    within("nav.navbar") { expect(page).to have_link("Edify", href: root_path) }
    logo = find("nav.navbar .navbar-brand img[alt='Edify']")
    expect(page.evaluate_script("arguments[0].complete && arguments[0].naturalWidth > 0", logo)).to be(true)
  end

  it "leaves the mouse to the link, so the pointer is the same all over the logo" do
    visit new_user_session_path

    under_pointer = page.evaluate_script(<<~JS)
      (() => {
        const box = document.querySelector(".navbar-brand img").getBoundingClientRect()
        return document.elementFromPoint(box.left + box.width * 0.7, box.top + box.height / 2).className
      })()
    JS
    expect(under_pointer).to eq("navbar-brand")
  end
end
