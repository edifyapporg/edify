require "rails_helper"

RSpec.describe "API v1 song writes" do
  let(:user) { users(:sunny_music) }
  let(:unit) { units(:sunny_hills) }
  let(:api_token) { ::ApiToken.create!(user: user, name: "Spec token", access: "read_write") }
  let(:headers) { { "Authorization" => "Bearer #{api_token.plaintext_token}", "Content-Type" => "application/json" } }
  let(:json) { response.parsed_body }
  let(:meeting) { unit.meetings.create!(date: Date.new(2026, 12, 6), meeting_type: :sacrament_meeting) }
  let(:original_songs) do
    [["opening_hymn", "The Morning Breaks #1"], ["prelude", "Air on the G String"], ["prelude", "Prelude in C"]]
  end

  before do
    meeting.songs.create!(song_type: :opening_hymn, title: "The Morning Breaks #1")
    meeting.songs.create!(song_type: :prelude, title: "Prelude in C")
    meeting.songs.create!(song_type: :prelude, title: "Air on the G String")
  end

  def set_songs(songs, date: "2026-12-06", **params)
    put api_v1_meeting_songs_path(date), params: { songs: songs, **params }.to_json, headers: headers
  end

  def stored_songs
    meeting.songs.reload.sort_by { [::Song.song_types[it.song_type], it.title] }.map { [it.song_type, it.title] }
  end

  describe "PUT /api/v1/meetings/:date/songs" do
    it "previews the changes and the meeting as it would be, changing nothing" do
      set_songs({ opening_hymn: 2, sacrament_hymn: "169", prelude: nil })

      expect(response).to have_http_status(:ok)
      expect(json["dry_run"]).to be(true)
      # Songs of one type have no order among themselves, so neither do their changes.
      expect(json["changes"]).to contain_exactly(
        { "action" => "update", "record" => "song",
          "before" => { "song_type" => "opening_hymn", "title" => "The Morning Breaks #1" },
          "after" => { "song_type" => "opening_hymn", "title" => "The Spirit of God #2" } },
        { "action" => "create", "record" => "song", "before" => nil,
          "after" => { "song_type" => "sacrament_hymn", "title" => "As Now We Take the Sacrament #169" } },
        { "action" => "destroy", "record" => "song",
          "before" => { "song_type" => "prelude", "title" => "Prelude in C" }, "after" => nil },
        { "action" => "destroy", "record" => "song",
          "before" => { "song_type" => "prelude", "title" => "Air on the G String" }, "after" => nil }
      )
      expect(json.dig("meeting", "songs")).to eq(
        [{ "song_type" => "opening_hymn", "title" => "The Spirit of God #2" },
         { "song_type" => "sacrament_hymn", "title" => "As Now We Take the Sacrament #169" }]
      )
      expect(stored_songs).to eq(original_songs)
    end

    it "makes exactly those changes when dry_run is false, leaving types not named alone, and logs them" do
      meeting.songs.create!(song_type: :closing_hymn, title: "Abide with Me #166")
      allow(::Rails.logger).to receive(:info).and_call_original

      set_songs({ opening_hymn: 2, musical_number: " I Know That My  Redeemer Lives ", prelude: nil }, dry_run: false)

      expect(response).to have_http_status(:ok)
      expect(stored_songs).to eq([["opening_hymn", "The Spirit of God #2"],
                                  ["musical_number", "I Know That My Redeemer Lives"],
                                  ["closing_hymn", "Abide with Me #166"]])
      expect(::Rails.logger).to have_received(:info).with(/\A\[write\] via=api .* action=destroy song_id=\d+\z/).twice
    end

    it "answers with the meeting as saved, without the songs it removed" do
      set_songs({ opening_hymn: 2, prelude: nil }, dry_run: false)

      expect(json["meeting"]["songs"].pluck("song_type", "title")).to eq([["opening_hymn", "The Spirit of God #2"]])
      expect(json["meeting"]["songs"].pluck("song_type", "title")).to eq(stored_songs)
    end

    it "replaces every song of a type with the one given" do
      set_songs({ prelude: "Prelude in C" }, dry_run: false)
      expect(stored_songs).to eq([["opening_hymn", "The Morning Breaks #1"], ["prelude", "Prelude in C"]])
    end

    describe "a list, for several songs of one type" do
      it "keeps the songs it names, retitles another for a new title, and creates the rest" do
        set_songs({ prelude: ["Prelude in C", "Clair de Lune", 2] }, dry_run: false)

        expect(json["changes"].pluck("action", "before", "after")).to contain_exactly(
          ["update", { "song_type" => "prelude", "title" => "Air on the G String" },
           { "song_type" => "prelude", "title" => "Clair de Lune" }],
          ["create", nil, { "song_type" => "prelude", "title" => "The Spirit of God #2" }]
        )
        expect(stored_songs).to eq([["opening_hymn", "The Morning Breaks #1"], ["prelude", "Clair de Lune"],
                                    ["prelude", "Prelude in C"], ["prelude", "The Spirit of God #2"]])
      end

      it "removes the songs it leaves out" do
        set_songs({ prelude: ["Prelude in C"] }, dry_run: false)
        expect(json["changes"].pluck("action")).to eq(["destroy"])
        expect(stored_songs).to eq([["opening_hymn", "The Morning Breaks #1"], ["prelude", "Prelude in C"]])
      end

      it "changes nothing for the titles already there, in any order" do
        set_songs({ prelude: ["Prelude in C", "Air on the G String"] }, dry_run: false)
        expect(json["changes"]).to eq([])
      end

      it "removes every song of the type when empty" do
        set_songs({ prelude: [] }, dry_run: false)
        expect(stored_songs).to eq([["opening_hymn", "The Morning Breaks #1"]])
      end
    end

    it "changes nothing when the songs are already set, so a repeat is harmless" do
      set_songs({ opening_hymn: 1, sacrament_hymn: nil }, dry_run: false)

      expect(json["changes"]).to eq([])
      expect(stored_songs).to eq(original_songs)
    end

    it "refuses a number that isn't a hymn, changing nothing" do
      set_songs({ opening_hymn: 2, closing_hymn: 9999 }, dry_run: false)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]["message"]).to eq("closing_hymn: 9999 isn't a hymn number. Give the song's title instead.")
      expect(stored_songs).to eq(original_songs)
    end

    [
      [{}, "songs must name at least one of opening_hymn, "],
      [{ opening_hym: 2 }, "songs can't include opening_hym. Use opening_hymn, "],
      [{ opening_hymn: "  " }, "opening_hymn can't include an empty title. Use null to remove its songs."],
      [{ prelude: ["Air on the G String", ""] }, "prelude can't include an empty title. Use null to remove its songs."],
      [{ prelude: ["Air on the G String", 9999] }, "prelude: 9999 isn't a hymn number. Give the song's title instead."],
      [{ opening_hymn: [[2]] }, "opening_hymn must be a hymn number, a title, a list of them, or null to remove its"],
      [{ opening_hymn: { number: 2 } }, "opening_hymn must be a hymn number, a title, a list of them, or null to "],
      ["opening_hymn", "songs must name at least one of "],
    ].each do |songs, message|
      it "refuses #{songs.inspect}" do
        set_songs(songs, dry_run: false)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json["error"]["message"]).to start_with(message)
        expect(stored_songs).to eq(original_songs)
      end
    end

    it "is not found when the date has no meeting, pointing to meeting creation" do
      set_songs({ opening_hymn: 2 }, date: "2026-12-13", dry_run: false)
      expect(response).to have_http_status(:not_found)
      expect(json["error"]["message"]).to start_with("The ward has no meeting on 2026-12-13. Create the meeting first")
    end

    context "with the bishopric" do
      let(:user) { users(:sunny_bishopric) }

      it "may set songs" do
        set_songs({ opening_hymn: 2 }, dry_run: false)
        expect(response).to have_http_status(:ok)
      end
    end

    context "with a read-only token" do
      let(:api_token) { ::ApiToken.create!(user: user, name: "Reader") }

      it "is forbidden, changing nothing" do
        set_songs({ prelude: nil }, dry_run: false)
        expect(json["error"]["code"]).to eq("insufficient_scope")
        expect(stored_songs).to eq(original_songs)
      end
    end

    context "with a clerk, whose role can't change songs" do
      let(:user) { users(:sunny_clerk) }
      let(:api_token) { ::ApiToken.create!(user: user, name: "Old token").tap { it.update!(scopes: %w[read write]) } }

      it "is forbidden, changing nothing" do
        set_songs({ prelude: nil }, dry_run: false)
        expect(response).to have_http_status(:forbidden)
        expect(json["error"]["code"]).to eq("forbidden")
        expect(stored_songs).to eq(original_songs)
      end
    end

    context "with a leader from another unit" do
      let(:user) { users(:pleasant_one) }

      it "can't reach this unit's meeting" do
        set_songs({ prelude: nil }, dry_run: false)
        expect(response).to have_http_status(:not_found)
        expect(stored_songs).to eq(original_songs)
      end
    end
  end
end
