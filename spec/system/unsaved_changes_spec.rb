require "rails_helper"

# Leaving a page while a form opened in place holds changes asks first, so what was typed isn't lost without a word.
describe "Leaving a page with unsaved changes", :js do
  let(:unit) { units(:sunny_hills) }
  let(:date) { 10.days.from_now.to_date }
  let!(:meeting) { unit.meetings.create!(date: date, meeting_type: :sacrament_meeting) }
  let!(:later) { unit.meetings.create!(date: date + 7, meeting_type: :sacrament_meeting) }
  let(:message) { "You have unsaved changes. Leave this page and discard them?" }

  before do
    login_as users(:sunny_bishopric), scope: :user
    visit meeting_path(meeting)
    find("a[aria-label='Add contributors']").click
  end

  def go_to_later_meeting
    find("nav[aria-label='Meeting navigation'] a[href='#{meeting_path(later)}']").click
  end

  it "stays, keeping what was typed, when the viewer chooses not to leave" do
    fill_in "Presiding", with: "Example, Presider"

    dismiss_confirm(message) { go_to_later_meeting }

    expect(page).to have_current_path(meeting_path(meeting))
    expect(page).to have_field("Presiding", with: "Example, Presider")
  end

  it "leaves when the viewer confirms" do
    fill_in "Presiding", with: "Example, Presider"

    accept_confirm(message) { go_to_later_meeting }

    expect(page).to have_current_path(meeting_path(later))
  end

  it "leaves without asking when the open form is unchanged" do
    expect(page).to have_field("Presiding")

    go_to_later_meeting

    expect(page).to have_current_path(meeting_path(later))
  end

  it "leaves without asking once the changes are cancelled" do
    fill_in "Presiding", with: "Example, Presider"
    click_link "Cancel"
    expect(page).to have_no_field("Presiding")

    go_to_later_meeting

    expect(page).to have_current_path(meeting_path(later))
  end

  it "doesn't ask when Escape cancels the changes" do
    fill_in "Presiding", with: "Example, Presider"

    find_field("Presiding").send_keys(:escape)

    expect(page).to have_no_field("Presiding")
  end

  it "opens another section's form without asking, keeping the changed one" do
    fill_in "Presiding", with: "Example, Presider"

    find("a[aria-label='Add music']").click

    expect(page).to have_css("form[action='#{update_music_meeting_path(meeting)}']")
    expect(page).to have_field("Presiding", with: "Example, Presider")
  end

  # A link loading another meeting into the frame that holds this one, as on a wide screen the meetings list's rows
  # will. The page has no such link of its own yet, so the spec adds one.
  context "when a link loads the frame holding the changed form" do
    def load_later_meeting_into_pane
      page.execute_script(<<~JS)
        const link = document.createElement("a")
        link.href = "#{meeting_path(later)}"
        link.dataset.turboFrame = "meeting_pane"
        link.textContent = "Load later meeting"
        document.querySelector("main").prepend(link)
      JS
      click_link "Load later meeting"
    end

    it "stays, keeping what was typed, when the viewer chooses not to leave" do
      fill_in "Presiding", with: "Example, Presider"

      dismiss_confirm(message) { load_later_meeting_into_pane }

      expect(page).to have_field("Presiding", with: "Example, Presider")
      expect(page).to have_no_css("#page_meeting_#{later.id}")
    end

    it "loads the meeting when the viewer confirms" do
      fill_in "Presiding", with: "Example, Presider"

      accept_confirm(message) { load_later_meeting_into_pane }

      expect(page).to have_css("#meeting_pane #page_meeting_#{later.id}")
    end

    it "loads the meeting without asking when the open form is unchanged" do
      expect(page).to have_field("Presiding")

      load_later_meeting_into_pane

      expect(page).to have_css("#meeting_pane #page_meeting_#{later.id}")
    end
  end

  it "leaves without asking from an unchanged form whose type picker opened on its first choice" do
    visit meetings_path
    click_link "Add"
    expect(page).to have_select("meeting_meeting_type", selected: "Sacrament Meeting")

    within(".navbar") { click_link "Talks" }

    expect(page).to have_current_path(talks_path)
  end
end
