module EdifyMcp
  module Tools
    # The MCP counterpart of PUT /api/v1/meetings/:date/songs, sharing Songs::Update and its answer.
    class SetSongs < Tool
      SONG_VALUE = {
        type: ["integer", "string", "array", "null"],
        items: { type: ["integer", "string"] },
        description: "A hymn number (85 or \"#85\"), the song's title, a list of them for several songs of this " \
                     "type, or null to remove this type's songs."
      }.freeze

      tool_name "set_songs"
      title "Set a meeting's songs"
      description <<~DESC.squish
        Sets or removes the songs of the ward's meeting on a date, by type. For each type given, a hymn number is
        looked up in the hymnbook. For an opening, sacrament, congregational or closing hymn, a title that is a hymn's
        whole title is stored with its number, and the preview's hymn_match says whether the title matched one hymn,
        none, or several; for several, ask the leader which number is meant (search_hymns lists them) and give the
        number. A musical number, prelude or postlude title is stored exactly as given, since it is often an
        arrangement, so give a number there only when it is the hymn as printed. A list
        gives several songs of that type (such as two preludes) and should be in program order, and null removes that
        type's songs. A value replaces every song of its type, so include any song of that type that should stay; types
        left out stay as they are. The meeting must exist; if it doesn't, ask the leader which kind of meeting it is and
        use create_meeting first.
        With dry_run true (the default) nothing is saved: show the leader the preview, and call again with dry_run false
        only after the leader confirms.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          songs: {
            type: "object",
            properties: ::Song.song_types.keys.index_with { SONG_VALUE },
            minProperties: 1,
            additionalProperties: false,
            description: 'The songs to set, by type, such as {"opening_hymn": 2, "prelude": ["Air", 1001], ' \
                         '"musical_number": null}.'
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date", "songs"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: true, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(date:, songs:, server_context:, dry_run: true)
          arguments = { date: date, songs: songs, dry_run: dry_run }
          write(server_context, arguments, record: ::Song, query: :update?) do |context|
            ::Songs::Update.call(**context, songs: songs.to_h, dry_run: dry_run)
          end
        end
      end
    end
  end
end
