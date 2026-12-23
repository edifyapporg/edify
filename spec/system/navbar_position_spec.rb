require "rails_helper"

# On a wide screen the navigation bar stays at the top of the window as the page scrolls, with the meetings list held
# just below it. On a phone the bar scrolls away with the page.
describe "The navigation bar as the page scrolls", :js do
  let(:unit) { units(:sunny_hills) }

  before do
    login_as users(:sunny_bishopric), scope: :user
    20.times { |weeks| unit.meetings.create!(date: Date.current - (7 * weeks), meeting_type: :sacrament_meeting) }
  end

  after { page.current_window.resize_to(1536, 1152) }

  # The top and bottom of each element, in the window, after scrolling the page down.
  def positions_after_scrolling
    page.evaluate_script(<<~JS)
      (function() {
        window.scrollTo({ top: 200, behavior: "instant" })
        const box = (selector) => {
          const rect = document.querySelector(selector).getBoundingClientRect()
          return { top: rect.top, bottom: rect.bottom }
        }
        return { navbar: box("nav.navbar"), list: box(".meetings-list"), window: window.innerHeight, scrolled: window.scrollY }
      })()
    JS
  end

  it "stays in view on a wide screen, with the list below it and inside the window" do
    # Talks enough to make the meeting beside the list longer than the window, so the list stays put as the page
    # scrolls.
    meeting = unit.meetings.order(:date).last
    8.times { |n| meeting.talks.create!(speaker_name: "Speaker #{n}, Ann") }
    page.current_window.resize_to(1536, 700)
    visit meeting_path(meeting)
    expect(page).to have_css(".meetings-list [aria-current]")

    at = positions_after_scrolling

    expect(at["scrolled"]).to be > 0
    expect(at["navbar"]["top"]).to eq(0)
    expect(at["list"]["top"]).to be >= at["navbar"]["bottom"]
    expect(at["list"]["bottom"]).to be <= at["window"]
  end

  it "scrolls away on a phone" do
    page.current_window.resize_to(390, 844)
    visit meetings_path
    expect(page).to have_css("#meetings")

    at = positions_after_scrolling

    expect(at["scrolled"]).to be > 0
    expect(at["navbar"]["bottom"]).to be < 0
  end
end
