require "rails_helper"

# On a wide screen the meetings list and a meeting sit side by side, on the list's page and on each meeting's page
# alike. Which columns show at which width is CSS; these check what each page sends.
RSpec.describe "The meetings list beside a meeting" do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  let(:meeting) { unit.meetings.create!(date: Date.current + 7, meeting_type: :sacrament_meeting) }
  let(:later) { unit.meetings.create!(date: Date.current + 14, meeting_type: :sacrament_meeting) }
  let(:frame_headers) { { "Turbo-Frame" => "meeting_pane" } }
  let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    login_as user, scope: :user
    meeting && later
  end

  def body = response.parsed_body

  def row(meeting)
    body.at_css("##{ActionView::RecordIdentifier.dom_id(meeting)}")
  end

  describe "a meeting's page" do
    it "shows the list with the meeting's row selected, beside the meeting" do
      get meeting_path(meeting)

      expect(row(meeting)["aria-current"]).to eq("true")
      expect(row(later)["aria-current"]).to be_nil
      expect(body.at_css("turbo-frame#meeting_pane[target=_top] #page_meeting_#{meeting.id}")).to be_present
    end

    it "counts as viewing the list, so the list's rows flash only what changed since" do
      user.update_column(:meetings_list_last_viewed_at, 1.hour.ago)

      get meeting_path(meeting)

      expect(row(later)["data-highlight-since-value"].to_f).to be_within(1).of(1.hour.ago.to_f)
      expect(user.reload.meetings_list_last_viewed_at).to be_within(1.second).of(Time.current)
    end

    it "names its view Summary, not Music" do
      get meeting_path(meeting)

      expect(body.at_css("header .dropdown-toggle").text.squish).to eq("Summary")
    end

    it "asks the list's own page for more meetings, with the list's filter" do
      22.times { |weeks| unit.meetings.create!(date: Date.current + (21 + (weeks * 7)), meeting_type: :sacrament_meeting) }

      get meeting_path(meeting, q: { meeting_type_eq: Meeting.meeting_types[:sacrament_meeting] })

      more = URI.parse(body.at_css("#pager a")["href"])
      expect(more.path).to eq(meetings_path)
      expect(Rack::Utils.parse_nested_query(more.query))
        .to include("page" => "2", "q" => { "meeting_type_eq" => Meeting.meeting_types[:sacrament_meeting].to_s })
    end

    context "when loaded into the frame beside the list" do
      it "sends only the meeting, and doesn't count as viewing the list" do
        user.update_column(:meetings_list_last_viewed_at, 1.hour.ago)

        get meeting_path(meeting), headers: frame_headers

        expect(body.at_css("turbo-frame#meeting_pane #page_meeting_#{meeting.id}")).to be_present
        expect(body.at_css("#meetings")).to be_nil
        expect(user.reload.meetings_list_last_viewed_at).to be_within(1).of(1.hour.ago)
      end
    end
  end

  describe "the list's page" do
    it "opens the soonest meeting still to come beside the list, once its column shows" do
      get meetings_path

      frame = body.at_css("turbo-frame#meeting_pane")
      expect(frame["src"]).to eq(meeting_path(meeting))
      expect(frame["loading"]).to eq("lazy")
      expect(frame["target"]).to eq("_top")
      expect(row(meeting)["aria-current"]).to eq("true")
    end

    it "opens the latest meeting when none is still to come" do
      to_come = unit.meetings.occurring_on_or_after(Date.current)
      Talk.where(meeting: to_come).delete_all
      to_come.destroy_all
      latest = unit.meetings.order(date: :desc).first

      get meetings_path

      expect(body.at_css("turbo-frame#meeting_pane")["src"]).to eq(meeting_path(latest))
    end
  end

  it "updates the meeting's row in the list when the meeting changes on its page" do
    post meeting_talks_path(meeting), params: { talk: { speaker_name: "Smith, Jane" } }, headers: stream_headers

    stream = Nokogiri::HTML.fragment(response.body).at_css("turbo-stream[action=replace][target=#{ActionView::RecordIdentifier.dom_id(meeting)}]")
    expect(stream).to be_present
    expect(stream.at_css("template a")["aria-current"]).to eq("true")
    expect(stream.at_css("template a").text).to include("Jane S.")
  end
end
