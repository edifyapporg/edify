require "rails_helper"

# A meeting page that's open shows changes made elsewhere (another browser, the API or MCP) without being reloaded.
# Each change here is made directly, as those paths do, and its broadcast job is run so the page hears the refresh.
describe "Live updates to meeting pages", :js do
  include ActiveJob::TestHelper

  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }

  before { login_as users(:sunny_bishopric), scope: :user }

  def wait_for_listening
    expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
  end

  # Makes a change the way the API or MCP would, then delivers the refresh it broadcasts.
  def change_elsewhere(&)
    perform_enqueued_jobs(&)
  end

  # Drops the page's connection, as a deploy or a sleeping laptop does.
  def drop_connection
    ActionCable.server.connections.each { it.close(reason: "server_restart", reconnect: true) }
    50.times { ActionCable.server.connections.empty? ? break : sleep(0.1) }
    expect(ActionCable.server.connections).to be_empty
    expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all)
  end

  # Coming back to a page makes Action Cable reconnect at once, rather than at its next check, seconds later. The
  # stream source's connected attribute can't tell when it has, as the refresh that follows removes it.
  def reconnect
    page.execute_script("document.dispatchEvent(new Event('visibilitychange', { bubbles: true }))")
  end

  # Holds back the next meeting page after it's rendered, as a slow network does, while the block runs.
  def while_page_loads
    rendered = Queue.new
    sent = Queue.new
    allow(MeetingsController).to receive(:new).and_wrap_original do |new|
      new.call.tap do |controller|
        allow(controller).to receive(:show).and_wrap_original do |show|
          show.call
          controller.render
          rendered << true
          sent.pop(timeout: 5)
        end
      end
    end
    yield(-> { rendered.pop(timeout: 5) || raise("The page wasn't fetched") })
  ensure
    sent.close
  end

  # "Show More" loads the next page when the pager scrolls into view.
  def load_every_page
    5.times do
      break if page.has_text?("End of List", wait: 1)

      page.scroll_to(find_by_id("pager"))
    end
    expect(page).to have_text("End of List")
  end

  def row
    find("##{ActionView::RecordIdentifier.dom_id(meeting)}")
  end

  it "shows a talk added elsewhere on the meeting's page" do
    visit meeting_path(meeting)
    wait_for_listening

    change_elsewhere { meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude") }

    expect(find("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}")).to have_text("Smith, Jane")
  end

  it "shows a talk added elsewhere in the meeting's row on the meetings list, keeping a form the viewer has open" do
    meeting
    visit meetings_path
    wait_for_listening

    click_link "Add", href: new_meeting_path
    fill_in "meeting_date", with: "2/7/2027"

    change_elsewhere { meeting.talks.create!(speaker_name: "Smith, Jane") }

    expect(row).to have_text("Jane S.")
    expect(page).to have_field("meeting_date", with: "2/7/2027")
  end

  it "shows a song added elsewhere while the page was disconnected, once it reconnects" do
    visit meeting_path(meeting)
    wait_for_listening
    drop_connection
    change_elsewhere { meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }
    meeting_page = find("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}")
    expect(meeting_page).to have_no_text("The Spirit of God #2")

    reconnect

    expect(meeting_page).to have_text("The Spirit of God #2")
  end

  # The first refresh morphs the page, which mustn't make it forget that it was connected before.
  it "catches up each time the connection drops, keeping a form the viewer has open" do
    visit meeting_path(meeting)
    wait_for_listening
    click_link "Add talk"
    fill_in "talk_speaker_name", with: "Lee, Ann"
    meeting_page = find("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}")

    { opening_hymn: "The Spirit of God #2", closing_hymn: "Now Let Us Rejoice #3" }.each do |song_type, title|
      drop_connection
      change_elsewhere { meeting.songs.create!(song_type: song_type, title: title) }
      reconnect
      expect(meeting_page).to have_text(title)
    end

    expect(page).to have_field("talk_speaker_name", with: "Lee, Ann")
  end

  it "doesn't refresh when it first connects" do
    visit meeting_path(meeting)
    wait_for_listening
    sleep 0.5 # Longer than Turbo waits before it refreshes.

    fetches = page.evaluate_script("performance.getEntriesByName(window.location.href, 'resource').length")
    expect(fetches).to eq(0)
  end

  # As when an assistant makes several changes in a row. Turbo ignores a refresh that comes during a load.
  it "shows a change made while the page is loading an earlier one" do
    visit meeting_path(meeting)
    wait_for_listening

    while_page_loads do |wait_until_rendered|
      change_elsewhere { meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }
      wait_until_rendered.call
      change_elsewhere { meeting.songs.create!(song_type: :closing_hymn, title: "Now Let Us Rejoice #3") }
      sleep 0.5 # Longer than Turbo waits before it refreshes, so the refresh is dropped.
    end

    meeting_page = find("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}")
    expect(meeting_page).to have_text("The Spirit of God #2")
    expect(meeting_page).to have_text("Now Let Us Rejoice #3")
  end

  it "fetches the page once for one change" do
    visit meeting_path(meeting)
    wait_for_listening
    change_elsewhere { meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }
    expect(page).to have_text("The Spirit of God #2")
    sleep 0.5 # Longer than Turbo waits before it refreshes.

    fetches = page.evaluate_script("performance.getEntriesByName(window.location.href, 'resource').length")
    expect(fetches).to eq(1)
  end

  it "marks a dragged talk's refresh so the page that moved it skips it" do
    meeting.talks.create!(speaker_name: "Smith, Jane")
    second = meeting.talks.create!(speaker_name: "Lee, Ann")
    visit meeting_path(meeting)
    wait_for_listening

    # Pressed, moved and released as a person would: the drag listens to the pointer (drag_controller), and Capybara's
    # drag_to imitates the browser's own drag and drop instead.
    handle = find("[data-id='#{second.id}'] .handle").native
    expect do
      page.driver.browser.action.click_and_hold(handle).move_by(0, -10).move_by(0, -40).release.perform
      30.times { second.reload.position == 1 ? break : sleep(0.1) }
      expect(second.reload.position).to eq(1)
    end.to have_enqueued_job(::Turbo::Streams::BroadcastStreamJob).with(anything, content: a_string_including("request-id="))
  end

  # Bootstrap moves a tooltip's title into data-bs-original-title when it sets the tooltip up, and reads it from there.
  it "keeps tooltips working through a refresh, on talks already shown and talks added" do
    meeting.talks.create!(speaker_name: "Bartell, Randal", member: members(:bartell_randal))
    visit meeting_path(meeting)
    wait_for_listening
    meeting_page = find("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}")
    expect(meeting_page).to have_css("a[data-bs-original-title='Visit member page']", count: 1)

    change_elsewhere { meeting.talks.create!(speaker_name: "Predovic, Mohamed", member: members(:predovic_mohamed)) }

    expect(meeting_page).to have_text("Predovic, Mohamed")
    expect(meeting_page).to have_css("a[data-bs-original-title='Visit member page']", count: 2)
    expect(meeting_page).to have_no_css("a[title='Visit member page']")
  end

  it "keeps a meeting's page in place, saying the meeting no longer exists, when it's deleted elsewhere" do
    visit meeting_path(meeting)
    wait_for_listening

    change_elsewhere { meeting.destroy! }

    expect(page).to have_text("This meeting no longer exists.")
    expect(page).to have_current_path(meeting_path(meeting))
    expect(page).to have_link("Go to meetings", href: meetings_path)
  end

  # Notices live in the browser session, which every tab shares, so a notice set by the meeting's own page could show
  # on a meetings list open in another tab.
  it "leaves no notice for a meetings list in another tab when an open meeting's page sees it deleted" do
    visit meeting_path(meeting)
    wait_for_listening
    change_elsewhere { meeting.destroy! }
    expect(page).to have_text("This meeting no longer exists.")

    visit meetings_path

    expect(page).to have_no_css(".alert")
  end

  it "removes a meeting deleted elsewhere from the meetings list" do
    meeting
    visit meetings_path
    wait_for_listening
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(meeting)}")

    change_elsewhere { meeting.destroy! }

    expect(page).to have_no_css("##{ActionView::RecordIdentifier.dom_id(meeting)}")
  end

  it "keeps every page loaded with Show More through a refresh" do
    meeting
    visit meetings_path(limit: 3)
    load_every_page
    wait_for_listening
    expect(page).to have_current_path(/limit=#{unit.meetings.count}/)

    oldest = unit.meetings.order(:date).first
    change_elsewhere { meeting.talks.create!(speaker_name: "Smith, Jane") }

    expect(row).to have_text("Jane S.")
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(oldest)}")
    expect(page).to have_text("End of List")
  end

  it "shows a hymn chosen elsewhere on the music page" do
    meeting
    visit music_meetings_path
    wait_for_listening

    change_elsewhere { meeting.songs.create!(song_type: :sacrament_hymn, title: "As Now We Take the Sacrament #169") }

    expect(page).to have_css("#meetings tr", text: "As Now We Take the Sacrament #169")
  end

  it "shows a talk added elsewhere on the talks list, keeping the viewer's search" do
    meeting
    visit talks_path(q: { speaker_name_or_purpose_or_topic_i_cont: "Smith" })
    wait_for_listening

    change_elsewhere do
      meeting.talks.create!(speaker_name: "Smith, Jane")
      meeting.talks.create!(speaker_name: "Lee, Ann")
    end

    expect(page).to have_css("#talks", text: "Smith, Jane")
    expect(page).to have_no_css("#talks", text: "Lee, Ann")
  end
end
