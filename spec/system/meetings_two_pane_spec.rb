require "rails_helper"

# On a wide screen the meetings list sits on the left and a meeting on the right, on the list's page and on each
# meeting's page alike. On a phone each is a page of its own. The browser's window is wide unless a spec narrows it.
describe "The meetings list beside a meeting", :js do
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.current + 7, meeting_type: :sacrament_meeting) }
  let(:later) { unit.meetings.create!(date: Date.current + 14, meeting_type: :sacrament_meeting) }

  before do
    login_as users(:sunny_bishopric), scope: :user
    meeting && later
  end

  def dom_id(record, prefix = nil)
    ActionView::RecordIdentifier.dom_id(record, prefix)
  end

  # The browser reports a view of the list once it shows (meetings_controller.js), after the page has loaded.
  def wait_for_list_view_after(time)
    user = users(:sunny_bishopric)
    Timeout.timeout(Capybara.default_max_wait_time) do
      sleep 0.05 until user.reload.meetings_list_last_viewed_at&.>=(time)
    end
  end

  it "opens the soonest meeting still to come beside the list, and another meeting's page from its row" do
    visit meetings_path

    expect(page).to have_css("#meeting_pane ##{dom_id(meeting, :page)}")
    expect(page).to have_css("##{dom_id(meeting)}[aria-current]")

    find("##{dom_id(later)}").click

    expect(page).to have_current_path(meeting_path(later))
    expect(page).to have_css("#meeting_pane ##{dom_id(later, :page)}")
    expect(page).to have_css("##{dom_id(later)}[aria-current]")
    expect(page).to have_no_css("##{dom_id(meeting)}[aria-current]")
  end

  it "keeps the meeting's row current as the meeting changes beside it" do
    visit meeting_path(meeting)
    within("#meeting_pane") { click_link "Add talk" }
    fill_in "Speaker", with: "Smith, Jane"
    click_button "Save"

    expect(find("##{dom_id(meeting)}")).to have_text("Jane S.")
    expect(page).to have_css("##{dom_id(meeting)}[aria-current]")
  end

  it "counts the list beside a meeting as seen, so a change flashes there and not again on the list's page" do
    users(:sunny_bishopric).update_column(:meetings_list_last_viewed_at, 1.minute.ago)
    later.talks.create!(speaker_name: "Lee, Ann")
    opened = Time.current

    visit meeting_path(meeting)
    expect(page).to have_css("##{dom_id(later)}.bg-highlight-faded")
    wait_for_list_view_after(opened)
    visit meetings_path

    row = find("##{dom_id(later)}")
    expect(row["data-highlight-since-value"].to_f).to be >= row["data-highlight-created-value"].to_f
  end

  it "scrolls the list, not the page, to a meeting far down it" do
    20.times { |weeks| unit.meetings.create!(date: Date.current - (7 * (weeks + 1)), meeting_type: :sacrament_meeting) }
    far = unit.meetings.order(date: :desc).limit(20).last

    visit meeting_path(far)

    expect(page).to have_css("##{dom_id(far)}[aria-current]")
    in_view = page.evaluate_script(<<~JS)
      (function() {
        const row = document.getElementById("#{dom_id(far)}").getBoundingClientRect()
        return row.top >= 0 && row.bottom <= window.innerHeight
      })()
    JS
    expect(in_view).to be(true)
    expect(page.evaluate_script("window.scrollY")).to eq(0)
  end

  context "when on a phone" do
    before { page.current_window.resize_to(390, 844) }
    after { page.current_window.resize_to(1536, 1152) }

    it "shows a meeting's page without the list, and the list without a meeting" do
      visit meeting_path(meeting)

      expect(page).to have_css("##{dom_id(meeting, :page)}")
      expect(page).to have_no_css("#meetings", visible: :visible)

      visit meetings_path

      expect(page).to have_css("##{dom_id(meeting)}")
      expect(page).to have_no_css("##{dom_id(meeting, :page)}", visible: :all)
    end
  end
end
