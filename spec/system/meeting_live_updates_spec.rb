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

  # "Show More" loads the next page when the pager scrolls into view.
  def load_every_page
    5.times do
      break if page.has_text?("End of List", wait: 1)

      page.scroll_to(find_by_id("pager"))
    end
    expect(page).to have_text("End of List")
  end

  def card
    find("##{ActionView::RecordIdentifier.dom_id(meeting)}")
  end

  it "shows a talk added elsewhere on the meeting's page" do
    visit meeting_path(meeting)
    wait_for_listening

    change_elsewhere { meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude") }

    expect(find("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}")).to have_text("Smith, Jane")
  end

  it "shows a talk added elsewhere on the meetings list, keeping a talk form the viewer has open" do
    meeting
    visit meetings_path
    wait_for_listening

    within(card) { click_link "Add talk" }
    fill_in "talk_speaker_name", with: "Lee, Ann"

    change_elsewhere { meeting.talks.create!(speaker_name: "Smith, Jane") }

    expect(card).to have_text("Smith, Jane")
    expect(page).to have_field("talk_speaker_name", with: "Lee, Ann")
  end

  it "marks a dragged talk's refresh so the page that moved it skips it" do
    first = meeting.talks.create!(speaker_name: "Smith, Jane")
    second = meeting.talks.create!(speaker_name: "Lee, Ann")
    visit meeting_path(meeting)
    wait_for_listening

    handle = find("[data-id='#{second.id}'] .handle")
    expect do
      handle.drag_to(find("[data-id='#{first.id}'] .handle"))
      30.times { second.reload.position == 1 ? break : sleep(0.1) }
      expect(second.reload.position).to eq(1)
    end.to have_enqueued_job(::Turbo::Streams::BroadcastStreamJob).with(anything, content: a_string_including("request-id="))
  end

  it "keeps the meeting tab the viewer chose on the meetings list" do
    meeting
    visit meetings_path
    wait_for_listening

    within(card) { click_button "Music" }
    change_elsewhere { meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }

    expect(card).to have_text("The Spirit of God #2")
    expect(card).to have_css("button.nav-link.active", text: "Music")
  end

  # Bootstrap moves a tooltip's title into data-bs-original-title when it sets the tooltip up, and reads it from there.
  it "keeps tooltips working through a refresh, on talks already shown and talks added" do
    meeting.talks.create!(speaker_name: "Bartell, Randal", member: members(:bartell_randal))
    visit meetings_path
    wait_for_listening
    expect(card).to have_css("a[data-bs-original-title='Visit member page']", count: 1)

    change_elsewhere { meeting.talks.create!(speaker_name: "Predovic, Mohamed", member: members(:predovic_mohamed)) }

    expect(card).to have_text("Predovic, Mohamed")
    expect(card).to have_css("a[data-bs-original-title='Visit member page']", count: 2)
    expect(card).to have_no_css("a[title='Visit member page']")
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

    expect(card).to have_text("Smith, Jane")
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
