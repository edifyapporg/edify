module EdifyMcp
  module Tools
    # The MCP counterpart of PATCH /api/v1/meetings/:date, sharing Meetings::Update and its answer.
    class UpdateMeeting < Tool
      CONTRIBUTOR = { type: "string" }.freeze

      tool_name "update_meeting"
      title "Change a meeting"
      description <<~DESC.squish
        Changes the ward's meeting on a date: its type, its scheduler (the bishopric member responsible for finding
        its speakers), or who takes part: who presides and conducts, the chorister, the organist and the prayers. Only
        the fields given change; an empty string clears a contributor. The scheduler is "me", "unassigned", or a
        bishopric member's name. The meeting's date can't change, and a meeting with talks can't become a
        general_conference until they are moved or removed. It needs a bishopric, clerk or music role, and changing the scheduler needs a bishopric
        or clerk role. With
        dry_run true (the default) nothing is
        saved: show the leader the preview, and call again with dry_run false only after the leader confirms.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          meeting_type: {
            type: "string", enum: ::Meeting.meeting_types.keys,
            description: "The new kind of meeting. Ask the leader rather than guessing."
          },
          scheduler: {
            type: "string",
            description: 'Who finds the speakers: "me", "unassigned", or a bishopric member\'s full name.'
          },
          presider: CONTRIBUTOR.merge(description: "Who presides, or an empty string to clear it."),
          conductor: CONTRIBUTOR.merge(description: "Who conducts, or an empty string to clear it."),
          chorister: CONTRIBUTOR.merge(description: "The chorister, or an empty string to clear it."),
          organist: CONTRIBUTOR.merge(description: "The organist, or an empty string to clear it."),
          opening_prayer: CONTRIBUTOR.merge(description: "Who gives the opening prayer, or an empty string."),
          closing_prayer: CONTRIBUTOR.merge(description: "Who gives the closing prayer, or an empty string."),
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        # @param fields [Hash] whichever of Meetings::Update::FIELDS were given; the schema allows no others
        def call(date:, server_context:, dry_run: true, **fields)
          arguments = { date: date, dry_run: dry_run, **fields }
          # change_scheduler? (bishopric, clerk) is narrower than update?, so it covers both.
          query = fields.key?(:scheduler) ? :change_scheduler? : :update?
          write(server_context, arguments, record: ::Meeting, query: query) do |context|
            ::Meetings::Update.call(**context, dry_run: dry_run, **fields)
          end
        end
      end
    end
  end
end
