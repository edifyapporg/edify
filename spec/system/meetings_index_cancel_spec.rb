require "rails_helper"

# Cancelling a form opened on the meetings list puts back the list's own markup. The meeting's page draws the same
# frames differently, so Cancel loads the list, not the meeting's page.
describe "Cancelling a form on the meetings list", :js do
  let(:unit) { units(:sunny_hills) }
  let!(:meeting) { unit.meetings.create!(date: 10.days.from_now.to_date, meeting_type: :sacrament_meeting) }
  let!(:talk) { meeting.talks.create!(speaker_name: "Smith, Jane", topic: "Gratitude") }
  let!(:song) { meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }

  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meetings_path
  end

  # Each element in the frame with its classes, and the frame's text. Not the raw markup, which differs with every
  # render's CSRF tokens and once Bootstrap's tooltips have rewritten the titles.
  def frame_contents(id)
    page.evaluate_script(<<~JS)
      (() => {
        const frame = document.getElementById(#{id.to_json})
        const elements = Array.from(frame.querySelectorAll("*"), el => `${el.tagName}.${el.className}`)
        return [elements, frame.textContent.replace(/\\s+/g, " ").trim()]
      })()
    JS
  end

  def expect_cancel_restores(frame_id, link_selector, tab: nil)
    within("#meeting_#{meeting.id}") { click_button tab } if tab
    before = frame_contents(frame_id)
    within("##{frame_id}") { find(link_selector, match: :first).click }
    expect(page).to have_css("##{frame_id} [data-escape-cancel-target=link]")

    within("##{frame_id}") { find("[data-escape-cancel-target=link]").click }

    expect(page).to have_no_css("##{frame_id} [data-escape-cancel-target=link]")
    expect(frame_contents(frame_id)).to eq(before)
    expect(page).to have_current_path(meetings_path)
  end

  it "puts back a talk after editing it" do
    expect_cancel_restores("meeting_#{meeting.id}_talk_#{talk.id}", "a[href$='/talks/#{talk.id}/edit']")
  end

  it "puts back the Add talk button" do
    expect_cancel_restores("new_meeting_#{meeting.id}_talk", "a")
  end

  it "puts back a song after editing it" do
    expect_cancel_restores("meeting_#{meeting.id}_song_#{song.id}", "a[href$='/songs/#{song.id}/edit']", tab: "Music")
  end

  it "puts back the Add song button" do
    expect_cancel_restores("new_meeting_#{meeting.id}_song", "a", tab: "Music")
  end

  it "puts back a program role after editing it" do
    expect_cancel_restores("contributors_presider_name_meeting_#{meeting.id}", "a[href*='edit_contributors']",
                           tab: "Contributors")
  end

  it "puts back the meeting's card after editing the meeting" do
    expect_cancel_restores("meeting_#{meeting.id}", "a[href$='/meetings/#{meeting.id}/edit']")
  end
end
