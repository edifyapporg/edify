require "rails_helper"

# On a wide screen the meetings list sits on the left and a meeting on the right, on the list's page and on each
# meeting's page alike. On a phone each is a page of its own. The browser's window is wide unless a spec narrows it.
describe "The meetings list beside a meeting", :js do
  include ListViewHelpers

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

  # Set on the page's body before a click: still there afterwards if the click loaded only the pane, as Turbo replaces
  # the body when it loads a whole page.
  def mark_page
    page.execute_script("document.body.dataset.samePage = 'true'")
  end

  def same_page?
    page.evaluate_script("document.body.dataset.samePage === 'true'")
  end

  def step(direction)
    find("a[aria-label^='#{direction} meeting']").click
  end

  def have_selected(record)
    have_css("##{dom_id(record)}[aria-current]")
  end

  # Holds back every request for the meeting's page while the block runs, as a slow network does.
  def while_loading(record)
    asked = Queue.new
    sent = Queue.new
    allow(MeetingsController).to receive(:new).and_wrap_original do |new|
      new.call.tap do |controller|
        allow(controller).to receive(:show).and_wrap_original do |show|
          if controller.params[:id] == record.id.to_s
            asked << true
            sent.pop(timeout: 10)
          end
          show.call
        end
      end
    end
    yield(-> { asked.pop(timeout: 5) || raise("The meeting wasn't asked for") })
  ensure
    sent.close
  end

  # The narrowest screen with the list beside the meeting, a wider one, and a phone. The list hides what runs off a row.
  # The width is emulated, since Chrome's window can't be made as narrow as a phone.
  [992, 1200, 390].each do |width|
    it "fits each status inside the meeting's row on a screen #{width} px wide" do
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 844,
                                                                            deviceScaleFactor: 1, mobile: false)
      visit meetings_path

      statuses = find("##{dom_id(meeting)} .status-row")
      expect(statuses).to have_text("Contributors 0/6", normalize_ws: true)
      expect(page.evaluate_script("window.innerWidth")).to eq(width)
      expect(statuses.evaluate_script("this.scrollWidth <= this.clientWidth")).to be(true)
    ensure
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    end
  end

  it "opens the soonest meeting still to come beside the list, and another meeting there from its row" do
    visit meetings_path

    expect(page).to have_css("#meeting_pane ##{dom_id(meeting, :page)}")
    expect(page).to have_css("##{dom_id(meeting)}[aria-current]")

    mark_page
    find("##{dom_id(later)}").click

    expect(page).to have_current_path(meeting_path(later))
    expect(page).to have_css("#meeting_pane ##{dom_id(later, :page)}")
    expect(page).to have_css("##{dom_id(later)}[aria-current]")
    expect(page).to have_no_css("##{dom_id(meeting)}[aria-current]")
    expect(same_page?).to be(true)
  end

  it "opens a meeting clicked while the list's first one is still loading, and keeps it once that one arrives" do
    while_loading(meeting) do |wait_until_asked|
      visit meetings_path
      wait_until_asked.call

      find("##{dom_id(later)}").click

      expect(page).to have_css("#meeting_pane ##{dom_id(later, :page)}")
      expect(page).to have_current_path(meeting_path(later))
      expect(page).to have_css("##{dom_id(later)}[aria-current]")
    end

    # Long enough for the first meeting to arrive.
    sleep 0.5
    expect(page).to have_css("#meeting_pane ##{dom_id(later, :page)}")

    page.go_back

    expect(page).to have_current_path(meetings_path)
    expect(page).to have_css("#meeting_pane ##{dom_id(meeting, :page)}")
    expect(page).to have_css("##{dom_id(meeting)}[aria-current]")
  end

  it "steps to the earlier and later meetings in the pane, the selected row following" do
    visit meeting_path(meeting)
    mark_page

    step("Later")

    expect(page).to have_current_path(meeting_path(later))
    expect(page).to have_css("#meeting_pane ##{dom_id(later, :page)}")
    expect(page).to have_selected(later)
    expect(page).not_to have_selected(meeting)

    step("Earlier")

    expect(page).to have_current_path(meeting_path(meeting))
    expect(page).to have_css("#meeting_pane ##{dom_id(meeting, :page)}")
    expect(page).to have_selected(meeting)
    expect(same_page?).to be(true)
  end

  it "goes back to the meeting open before, with its row selected" do
    visit meeting_path(meeting)
    page.execute_script("document.addEventListener('turbo:load', () => document.body.dataset.visited = 'true')")
    find("##{dom_id(later)}").click
    expect(page).to have_css("#meeting_pane ##{dom_id(later, :page)}")
    # Turbo shows the meeting a moment before it finishes the visit (turbo:load). Back pressed in between, quicker than
    # a person could, can leave this meeting showing under the earlier one's address.
    expect(page).to have_css("body[data-visited]")

    page.go_back

    expect(page).to have_current_path(meeting_path(meeting))
    expect(page).to have_css("#meeting_pane ##{dom_id(meeting, :page)}")
    expect(page).to have_selected(meeting)
    expect(page).not_to have_selected(later)
  end

  it "scrolls the list to the selected row when a step goes past the rows in view" do
    20.times { |weeks| unit.meetings.create!(date: Date.current - (7 * (weeks + 1)), meeting_type: :sacrament_meeting) }
    rows = unit.meetings.order(date: :desc).limit(20).to_a
    visit meeting_path(rows.first)
    expect(page).to have_css("##{dom_id(rows.first)}[aria-current]")

    rows.drop(1).each do |row|
      step("Earlier")
      expect(page).to have_css("##{dom_id(row)}[aria-current]")
    end

    in_view = page.evaluate_script(<<~JS)
      (function() {
        const row = document.getElementById("#{dom_id(rows.last)}").getBoundingClientRect()
        return row.top >= 0 && row.bottom <= window.innerHeight
      })()
    JS
    expect(in_view).to be(true)
  end

  context "when the open meeting has a form with unsaved changes" do
    before do
      visit meeting_path(meeting)
      within("#meeting_pane") { click_link "Add talk" }
      fill_in "Speaker", with: "Smith, Jane"
    end

    it "asks before a row opens another meeting, and stays when told to" do
      dismiss_confirm(/unsaved changes/) { find("##{dom_id(later)}").click }

      expect(page).to have_current_path(meeting_path(meeting))
      expect(page).to have_field("Speaker", with: "Smith, Jane")
      expect(page).to have_selected(meeting)
    end

    it "opens the other meeting when told to" do
      accept_confirm(/unsaved changes/) { step("Later") }

      expect(page).to have_css("#meeting_pane ##{dom_id(later, :page)}")
      expect(page).to have_current_path(meeting_path(later))
      expect(page).to have_selected(later)
    end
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
    wait_for_list_view_after(users(:sunny_bishopric), opened)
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

    it "opens a meeting's page of its own from its row" do
      visit meetings_path
      mark_page

      find("##{dom_id(later)}").click

      expect(page).to have_css("##{dom_id(later, :page)}", visible: :visible)
      expect(page).to have_current_path(meeting_path(later))
      expect(same_page?).to be(false)
    end
  end
end
