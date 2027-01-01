require "rails_helper"

# The meeting's page (meetings/show), where its talks, music and contributors are planned.
RSpec.describe "Meeting page" do
  before { login_as user, scope: :user }

  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }
  # Later than any fixture, so the meetings either side are the ones made here.
  let(:date) { Date.new(2040, 3, 11) }
  let(:meeting_type) { :sacrament_meeting }
  let(:meeting) { unit.meetings.create!(date: date, meeting_type: meeting_type) }
  let(:html) { response.parsed_body }
  let(:page_element) { html.at_css("##{ActionView::RecordIdentifier.dom_id(meeting, :page)}") }

  # Each section heading's title and summary, without its action link.
  def headings
    page_element.css("[data-section-heading]").map { |heading| heading.css("h2, h2 + span").map(&:text).join(" ").squish }
  end

  def section_action(name)
    page_element.at_css("section[aria-label='#{name}'] [data-section-heading] a")
  end

  def heading_icons
    page_element.css("[data-section-heading] [role=img]")
  end

  describe "GET /meetings/:id" do
    it "shows the type, the full date and the Talks, Music and Contributors sections with their status" do
      meeting.talks.create!(speaker_name: "Smith, Jane", purpose: "Youth Speaker", topic: "Gratitude")
      meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")
      meeting.update!(presider_name: "Example, Presider")

      get meeting_path(meeting)

      expect(page_element.at_css("h1").text).to eq("Sacrament meeting")
      expect(page_element.text).to include("Sunday, 11 March 2040")
      expect(headings).to eq(["Talks 1 of 2 speakers", "Music 1 song", "Contributors 1 of 6 assigned"])
      expect(heading_icons.pluck("aria-label")).to all(eq("Needs attention"))
      expect(page_element.text).to include('Youth Speaker · "Gratitude"')
      expect(page_element.css(".text-warning-emphasis").map(&:text)).to all(eq("Not assigned"))
    end

    it "flags a meeting short of speakers that has no scheduler" do
      get meeting_path(meeting)

      scheduler = page_element.css("header div").find { it.text.squish == "Scheduler Unassigned" }
      expect(scheduler).to be_present
      expect(scheduler.at_css("[role=img]")["aria-label"]).to eq("Needs attention")
    end

    it "counts the songs, and says how many hymns are needed when there are none" do
      get meeting_path(meeting)

      expect(headings.second).to eq("Music None yet (3 hymns needed)")
      expect(page_element.text).to include("No songs yet")
    end

    it "counts more speakers than needed as all needed" do
      3.times { |i| meeting.talks.create!(speaker_name: "Smith, Speaker #{i}") }

      get meeting_path(meeting)

      expect(headings.first).to eq("Talks 3 of 3 speakers")
    end

    it "keeps the frames and ids that the inline forms and drag to reorder use" do
      talk = meeting.talks.create!(speaker_name: "Smith, Jane")

      get meeting_path(meeting)

      expect(page_element.at_css("turbo-frame#meeting_#{meeting.id}_talks[data-controller='drag']")).to be_present
      expect(page_element.at_css("turbo-frame#meeting_#{meeting.id}_talk_#{talk.id}[data-id='#{talk.id}'] .handle"))
        .to be_present
      expect(page_element.at_css("turbo-frame#new_meeting_#{meeting.id}_talk")).to be_present
      expect(page_element.at_css("turbo-frame#page_music_meeting_#{meeting.id}")).to be_present
      expect(page_element.at_css("turbo-frame#page_contributors_meeting_#{meeting.id}")).to be_present
    end

    it "edits every contributor from one Add link in its heading, with no button on each role" do
      get meeting_path(meeting)

      expect(section_action("Contributors").text).to eq("Add")
      expect(page_element.css("a[href='#{edit_contributors_meeting_path(meeting)}']").size).to eq(1)
    end

    it "edits every song from one link in the music's heading, with no menu on each song" do
      get meeting_path(meeting)

      expect(section_action("Music").text).to eq("Add")
      expect(section_action("Music")["href"]).to eq(edit_music_meeting_path(meeting))

      meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")
      get meeting_path(meeting)

      expect(response.parsed_body.at_css("section[aria-label='Music'] [data-section-heading] a").text)
        .to eq("Edit")
      expect(response.parsed_body.css("section[aria-label='Music'] [data-bs-toggle='dropdown']")).to be_empty
    end

    it "says Edit in the Contributors heading once a role is filled" do
      meeting.update!(presider_name: "Example, Presider")

      get meeting_path(meeting)

      expect(section_action("Contributors").text).to eq("Edit")
      expect(section_action("Contributors")["aria-label"]).to eq("Edit contributors")
    end

    it "offers to move each talk to another Sunday, in the page's sheet" do
      talk = meeting.talks.create!(speaker_name: "Smith, Jane")

      get meeting_path(meeting)

      link = page_element.at_css("a[href='#{destinations_meeting_talk_path(meeting, talk)}']")
      expect(link.text).to eq("Move to another Sunday…")
      expect(link["data-turbo-frame"]).to eq("move_sheet")
      expect(html.at_css("dialog[data-controller=sheet] turbo-frame#move_sheet")).to be_present
    end

    it "links to the unit's meetings either side of this one" do
      earlier = unit.meetings.create!(date: date - 7, meeting_type: :testimony_meeting)
      later = unit.meetings.create!(date: date + 7, meeting_type: :sacrament_meeting)

      get meeting_path(meeting)

      nav = page_element.at_css("nav[aria-label='Meeting navigation']")
      expect(nav.at_css("a[href='#{meeting_path(earlier)}']").text.squish).to eq("4 Mar")
      expect(nav.at_css("a[href='#{meeting_path(later)}']").text.squish).to eq("18 Mar")
    end

    it "shows the later button disabled on the unit's last meeting, keeping its place" do
      get meeting_path(meeting)

      nav = page_element.at_css("nav[aria-label='Meeting navigation']")
      expect(nav.css("a[aria-label^='Later meeting']")).to be_empty
      expect(nav.css("a[aria-label^='Earlier meeting']").size).to eq(1)
      placeholder = nav.css("a, span").last
      expect(placeholder.name).to eq("span")
      expect(placeholder["aria-label"]).to eq("No later meeting")
      expect(placeholder["aria-disabled"]).to eq("true")
      expect(placeholder["class"]).to include("disabled")
    end

    it "shows the earlier button disabled on the unit's first meeting" do
      first = unit.meetings.create!(date: unit.meetings.minimum(:date) - 7, meeting_type: :sacrament_meeting)

      get meeting_path(first)

      nav = html.at_css("nav[aria-label='Meeting navigation']")
      expect(nav.css("a[aria-label^='Earlier meeting']")).to be_empty
      expect(nav.at_css("span[aria-label='No earlier meeting'][aria-disabled='true']")).to be_present
    end

    context "when the meeting is a stake conference" do
      let(:meeting_type) { :stake_conference }

      it "says the stake plans it, with talks and music to record but nothing marked as needed" do
        get meeting_path(meeting)

        expect(page_element.text).to include("The stake plans this meeting.")
        expect(headings).to eq(["Talks 0 speakers", "Music 0 songs"])
        expect(page_element.text).to include("Add talk")
        expect(page_element.text).not_to match(/Scheduler|Not assigned|needed/)
        expect(page_element.css("[role=img]")).to be_empty
      end

      it "shows its talks and songs, without offering to remind the speakers" do
        member = members(:bartell_randal)
        member.update!(email: "randal@example.com")
        meeting.talks.create!(speaker_name: member.name)
        meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")

        get meeting_path(meeting)

        expect(headings).to eq(["Talks 1 speaker", "Music 1 song"])
        expect(page_element.text).to include(member.name, "The Spirit of God #2")
        expect(page_element.css("a[href^='mailto:']")).to be_empty
        expect(page_element.css("[role=img]")).to be_empty

        meeting.update!(meeting_type: :sacrament_meeting)
        get meeting_path(meeting)

        expect(response.parsed_body.css("a[href^='mailto:']")).not_to be_empty
      end
    end

    context "when the meeting is a general conference" do
      let(:meeting_type) { :general_conference }

      it "says the Church plans it, with no sections" do
        get meeting_path(meeting)

        expect(page_element.text).to include("The Church plans general conference")
        expect(headings).to be_empty
      end
    end

    context "when the meeting is a testimony meeting" do
      let(:meeting_type) { :testimony_meeting }

      it "shows that talks don't apply, with the dash" do
        get meeting_path(meeting)

        expect(headings.first).to eq("Talks 0 speakers")
        expect(heading_icons.first["aria-label"]).to eq("Not applicable")
      end
    end

    context "when the meeting has already happened" do
      let(:date) { Date.current - 7 }

      it "shows the sections without status icons" do
        get meeting_path(meeting)

        expect(headings.first).to eq("Talks 0 of 2 speakers")
        expect(heading_icons).to be_empty
      end
    end

    context "when the user can't change talks, songs or the meeting" do
      let(:user) { users(:sunny_program) }

      it "shows the same sections without handles, menus or add buttons" do
        meeting.talks.create!(speaker_name: "Smith, Jane")
        meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")

        get meeting_path(meeting)

        expect(headings.size).to eq(3)
        expect(page_element.css(".handle, [data-bs-toggle='dropdown']")).to be_empty
        expect(page_element.text).not_to include("Add talk")
        expect(section_action("Music")).to be_nil
      end

      it "still lets the user fill in the contributors, as before" do
        get meeting_path(meeting)

        expect(section_action("Contributors")["href"]).to eq(edit_contributors_meeting_path(meeting))
      end
    end
  end

  describe "changes made on the page" do
    let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    def stream_targets
      Nokogiri::HTML.fragment(response.body).css("turbo-stream").map { [it["action"], it["target"]] }
    end

    it "re-renders the page when a talk is added" do
      post meeting_talks_path(meeting), params: { talk: { speaker_name: "Smith, Jane" } }, headers: stream_headers

      expect(stream_targets).to include(["replace", "page_meeting_#{meeting.id}"])
    end

    describe "the contributors' form" do
      let(:contributors_frame) { { "Turbo-Frame" => "page_contributors_meeting_#{meeting.id}" } }

      it "opens every role in one form when asked for from the Contributors section" do
        meeting.update!(presider_name: "Example, Presider")

        get edit_contributors_meeting_path(meeting), headers: contributors_frame

        form = html.at_css("turbo-frame#page_contributors_meeting_#{meeting.id} form")
        expect(form["action"]).to eq(update_contributors_meeting_path(meeting))
        expect(form.css("input[type=text]").pluck("name"))
          .to eq(Meeting::CONTRIBUTOR_TITLES.keys.map { "meeting[#{it}]" })
        expect(form.at_css("input[name='meeting[presider_name]']")["value"]).to eq("Example, Presider")
        expect(form.at_css("input[autofocus]")["name"]).to eq("meeting[conductor_name]")
      end

      it "opens the same form for every contributor when asked for outside the frame" do
        get edit_contributors_meeting_path(meeting)

        expect(html.css("form input[name^='meeting[']").pluck("name"))
          .to eq(Meeting::CONTRIBUTOR_TITLES.keys.map { "meeting[#{it}]" })
      end

      it "saves every role at once and re-renders the Contributors section" do
        patch update_contributors_meeting_path(meeting),
              params: { meeting: { presider_name: "Example, Presider", organist_name: "Example, Organist" } },
              headers: stream_headers.merge(contributors_frame)

        expect(meeting.reload.slice(:presider_name, :organist_name).values)
          .to eq(["Example, Presider", "Example, Organist"])
        expect(stream_targets).to include(["replace", "page_contributors_meeting_#{meeting.id}"])
      end
    end

    describe "the music's form" do
      # The fields shown, without the one in each row's template for "+ Another".
      def fields(type)
        html.css("input[name='songs[#{type}][]']:not([id$='NEW_FIELD'])")
      end

      it "has a row for each song type in program order, with a field for each song or one empty field" do
        meeting.songs.create!(song_type: :prelude, title: "Prelude one")
        meeting.songs.create!(song_type: :prelude, title: "Prelude two")
        meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")

        get edit_music_meeting_path(meeting), headers: { "Turbo-Frame" => "page_music_meeting_#{meeting.id}" }

        expect(html.css("form label[for]").map(&:text)).to eq(Song::PROGRAM_ORDER.map(&:humanize))
        expect(fields(:prelude).pluck("value")).to eq(["Prelude one", "Prelude two"])
        expect(fields(:sacrament_hymn).map { it["value"].to_s }).to eq([""])
        expect(html.at_css("input[autofocus]")["id"]).to eq("songs_sacrament_hymn_0")
        expect(html.css("[data-action='reveal-rows#show']").map { it.text.squish })
          .to eq(["+ Congregational hymn", "+ Musical number", "+ Postlude"])
        expect(html.at_css("template #songs_musical_number_NEW_FIELD")).to be_present
        expect(html.css("button[aria-label^='Another']").pluck("aria-label"))
          .to eq(["Another prelude", "Another congregational hymn", "Another musical number", "Another postlude"])
      end

      it "offers every hymn, in hymnbook order, on each song's field" do
        get edit_music_meeting_path(meeting), headers: { "Turbo-Frame" => "page_music_meeting_#{meeting.id}" }

        datalist = html.at_css("datalist#music_hymns_#{meeting.id}")
        numbers = datalist.css("option").map { it["value"][/#(\d+)\z/, 1].to_i }
        expect(numbers.size).to eq(::Edify::Hymns.database.size)
        expect(numbers).to eq(numbers.sort)
        expect(fields(:opening_hymn).pluck("list")).to eq(["music_hymns_#{meeting.id}"])
      end

      it "hides the empty rows of the song types a meeting often leaves out, behind a link for each" do
        meeting.songs.create!(song_type: :musical_number, title: "Solo one")

        get edit_music_meeting_path(meeting), headers: { "Turbo-Frame" => "page_music_meeting_#{meeting.id}" }

        rows = html.css("form .row")
        expect(rows.reject { it.classes.include?("d-none") }.pluck("data-song-type"))
          .to eq(%w[opening_hymn sacrament_hymn musical_number closing_hymn])
        expect(html.css("[data-action='reveal-rows#show']").map { it.text.squish })
          .to eq(["+ Prelude", "+ Congregational hymn", "+ Postlude"])
      end

      it "saves every song type at once, looking up hymn numbers and removing cleared songs" do
        meeting.songs.create!(song_type: :prelude, title: "Prelude one")

        patch update_music_meeting_path(meeting),
              params: { songs: { prelude: [""], opening_hymn: ["2"], musical_number: ["Solo one", "Solo two"] } },
              headers: stream_headers

        expect(meeting.songs.reload.map { [it.song_type, it.title] })
          .to eq([%w[opening_hymn The\ Spirit\ of\ God\ #2], ["musical_number", "Solo one"],
                  ["musical_number", "Solo two"]])
        expect(stream_targets).to include(["replace", "page_music_meeting_#{meeting.id}"])
      end

      it "shows why it can't save, keeping what was typed" do
        patch update_music_meeting_path(meeting), params: { songs: { opening_hymn: ["9999"] } },
                                                  headers: { "Turbo-Frame" => "page_music_meeting_#{meeting.id}" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at_css("[role=alert]").text).to include("9999 isn't a hymn number")
        expect(fields(:opening_hymn).pluck("value")).to eq(["9999"])
        expect(meeting.songs.reload).to be_empty
      end

      context "when the user can't change songs" do
        let(:user) { users(:sunny_program) }

        it "saves nothing" do
          patch update_music_meeting_path(meeting), params: { songs: { opening_hymn: ["2"] } }

          expect(meeting.songs.reload).to be_empty
        end
      end
    end

    it "re-renders the Contributors section when a role is filled" do
      patch update_contributors_meeting_path(meeting), params: { meeting: { presider_name: "Example, Presider" } },
                                                       headers: stream_headers

      expect(stream_targets).to include(["replace", "page_contributors_meeting_#{meeting.id}"])
    end

    describe "the meeting's form" do
      let(:header_frame) { { "Turbo-Frame" => "page_header_meeting_#{meeting.id}" } }

      it "opens in place of the page's heading when asked for from it, with Cancel back to the page" do
        get edit_meeting_path(meeting), headers: header_frame

        html = response.parsed_body
        form = html.at_css("turbo-frame#page_header_meeting_#{meeting.id} form")
        expect(form["action"]).to eq(meeting_path(meeting))
        expect(form.at_css("a[data-escape-cancel-target='link']")["href"]).to eq(meeting_path(meeting))
      end

      it "re-renders the whole page and its row in the list when saved from it, for a new date's earlier and later meetings" do
        patch meeting_path(meeting), params: { meeting: { meeting_type: "testimony_meeting" } },
                                     headers: stream_headers.merge(header_frame)

        expect(stream_targets).to eq([["replace", "page_meeting_#{meeting.id}"], ["replace", "meeting_#{meeting.id}"]])
      end

      it "shows its errors in place of the page's heading" do
        patch meeting_path(meeting), params: { meeting: { date: "" } }, headers: stream_headers.merge(header_frame)

        expect(response).to have_http_status(:unprocessable_content)
        frame = response.parsed_body.at_css("turbo-frame#page_header_meeting_#{meeting.id}")
        expect(frame.at_css("[role=alert]").text).to include("Date can't be blank")
      end

      it "leaves deleting the meeting to the whole page" do
        get meeting_path(meeting)

        delete_form = response.parsed_body.at_css("form[action='#{meeting_path(meeting)}']:has(.text-danger)")
        expect(delete_form["data-turbo-frame"]).to eq("_top")
      end
    end

    it "goes back to the meeting's page after editing the meeting on its own page" do
      patch meeting_path(meeting), params: { meeting: { meeting_type: "testimony_meeting" } }, headers: stream_headers

      expect(response).to redirect_to(meeting_path(meeting))
    end

    it "goes to the meetings list after deleting the meeting from its page" do
      delete meeting_path(meeting), headers: stream_headers

      expect(response).to redirect_to(meetings_url)
      expect(response).to have_http_status(:see_other)
      expect(Meeting.exists?(meeting.id)).to be(false)

      get meetings_url, headers: stream_headers # as Turbo follows the redirect
      expect(response.media_type).to eq("text/html")
    end

    it "stays on the meeting's page, with the reason, when a meeting with talks can't be deleted" do
      meeting.talks.create!(speaker_name: "Smith, Jane")

      delete meeting_path(meeting), headers: stream_headers

      expect(response).to redirect_to(meeting_path(meeting))
      expect(flash[:alert]).to eq("This meeting has talks. Delete them before deleting the meeting.")
    end
  end
end
