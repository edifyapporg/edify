require "rails_helper"

# The talk form asks the server, through Stimulus, when the speaker last spoke. This spec
# covers the round trip in a browser; the meeting page's spec covers the music form's.
describe "Last spoke message", :js do
  # meeting_6 is in Sunny Hills on 2022-05-15. Barrows, Kenneth spoke there on 2022-04-10.
  let(:meeting) { meetings(:meeting_6) }

  scenario "a bishopric member sees when the speaker last spoke" do
    login_as users(:sunny_bishopric), scope: :user
    visit new_meeting_talk_path(meeting)

    fill_in "Speaker", with: "Barrows, Kenneth"
    find_field("Speaker").send_keys(:tab)

    expect(page).to have_text(/previously spoke about 1 month before this meeting/i)
  end
end
