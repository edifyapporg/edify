module EdifyMcp
  module Tools
    # Enters many past meetings at once, with their talks and songs, through Meetings::Import. It has no API endpoint
    # yet, so it doesn't share EdifyMcp::Tool.write, which expects one date and one policy check.
    class ImportMeetings < Tool
      TALK = {
        type: "object",
        properties: {
          speaker: { type: "string", minLength: 1, description: "The speaker's name, as Last, First." },
          topic: { type: ["string", "null"], description: "The talk's topic, if known." },
          purpose: { type: ["string", "null"], description: "Why this speaker, if notable, such as Youth Speaker." },
        },
        required: ["speaker"],
        additionalProperties: false
      }.freeze
      CONTRIBUTOR = { type: ["string", "null"] }.freeze
      MEETING = {
        type: "object",
        properties: {
          date: { **MEETING_DATE_PROPERTY, description: "The meeting's date, as YYYY-MM-DD, today or earlier." },
          meeting_type: {
            type: "string", enum: ::Meeting.meeting_types.keys,
            description: "The kind of meeting. Ask the leader; never assume sacrament_meeting."
          },
          talks: { type: "array", items: TALK, description: "The talks, in program order." },
          presider: CONTRIBUTOR.merge(description: "Who presided."),
          conductor: CONTRIBUTOR.merge(description: "Who conducted."),
          chorister: CONTRIBUTOR.merge(description: "The chorister."),
          organist: CONTRIBUTOR.merge(description: "The organist."),
          opening_prayer: CONTRIBUTOR.merge(description: "Who gave the opening prayer."),
          closing_prayer: CONTRIBUTOR.merge(description: "Who gave the closing prayer."),
          songs: {
            type: "object",
            properties: ::Song.song_types.keys.index_with { SetSongs::SONG_VALUE },
            additionalProperties: false,
            description: 'The songs by type, as set_songs takes them, such as {"opening_hymn": 2, "prelude": ["Air"]}.'
          },
        },
        required: ["date", "meeting_type"],
        additionalProperties: false
      }.freeze

      tool_name "import_meetings"
      title "Import past meetings"
      description <<~DESC.squish
        Enters up to #{::Meetings::Import::MAX_MEETINGS} past meetings at once, each with its talks and songs, so a
        ward new to Edify can bring in its history from old programs or a spreadsheet; split a longer history into
        several calls. Take only what the import uses from those sources: each meeting's date and type, its presider,
        conductor, chorister, organist and prayers, by name, its speakers with their topics and purposes, and its
        songs. Leave everything else in them out of tool calls and out of replies to the leader, such as releases and
        sustainings, ordinances, announcements, missionaries' addresses and contact details. Give a talk a purpose
        only when the program states one. Ask the leader which kind of meeting each was (a fast Sunday is a
        testimony_meeting) rather than guessing. A general_conference takes no talks. Songs take the values set_songs takes. A date that already has a
        meeting is skipped and listed under skipped, so importing the same meetings again changes nothing; to add
        talks, songs or contributors to a meeting that already exists, use add_talk, set_songs and update_meeting. If any
        meeting can't be imported, nothing is saved and the error names each problem. The preview's member_match says whether each speaker's name matches one
        member of the ward, none, or several, and hymn_match does the same for congregational hymns; go over the
        speakers that match none or several with the leader, since a talk counts toward a member's speaking history only
        when its name matches, and a name several members share links only to the one still in the ward, if just one is. With dry_run true (the default) nothing is saved: show the leader the preview, and call
        again with dry_run false only after the leader confirms.
      DESC
      input_schema(
        properties: {
          meetings: {
            type: "array", items: MEETING, minItems: 1, maxItems: ::Meetings::Import::MAX_MEETINGS,
            description: "The meetings to import."
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["meetings"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(meetings:, server_context:, dry_run: true)
          meetings = meetings.map { it.to_h.transform_keys(&:to_s) }
          # The dates, not the whole batch: its speaker names would fill the log.
          log_call(server_context, { dates: meetings.pluck("date"), dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          error = role_error(user, meetings)
          return respond_with_error(error) if error

          result = recording_changes(server_context) do
            ::Meetings::Import.call(user: user, meetings: meetings, dry_run: dry_run, via: "mcp",
                                    client: server_context.auth_info.client_id)
          end
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end

        private

        # Creating meetings, talks and songs each have their own policy, as on the web.
        # @return [String, nil]
        def role_error(user, meetings)
          return "Your Edify role does not have access to this." unless authorized?(user, ::Meeting, :create?)
          if meetings.any? { it["talks"].present? } && !authorized?(user, ::Talk, :create?)
            return "Your Edify role can't add talks. Import the meetings without their talks."
          end
          return unless meetings.any? { it["songs"].present? } && !authorized?(user, ::Song, :create?)

          "Your Edify role can't add songs. Import the meetings without their songs."
        end
      end
    end
  end
end
