module EdifyMcp
  module Tools
    # The MCP counterpart of PATCH /api/v1/meetings/:date/talks/:position, sharing Talks::Update and its answer.
    class UpdateTalk < Tool
      tool_name "update_talk"
      title "Change a talk"
      description <<~DESC.squish
        Changes the speaker, topic or purpose of one talk in the ward's meeting on a date. Name the talk by its position
        and its current speaker, both as get_meeting shows them. Only the fields given change; an empty string empties
        a topic or purpose. With dry_run true (the default) nothing is saved: show the leader the preview, and call
        again with dry_run false only after the leader confirms.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          position: POSITION_PROPERTY,
          speaker: CURRENT_SPEAKER_PROPERTY,
          new_speaker: { type: "string", minLength: 1, description: "A replacement speaker's name, as Last, First." },
          topic: { type: "string", description: "The new topic, or an empty string to empty it." },
          purpose: { type: "string", description: "The new purpose, or an empty string to empty it." },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date", "position", "speaker"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        # @param fields [Hash] whichever of new_speaker, topic and purpose were given; the schema allows no others
        def call(date:, position:, speaker:, server_context:, dry_run: true, **fields)
          arguments = { date: date, position: position, speaker: speaker, dry_run: dry_run, **fields }
          write(server_context, arguments, record: ::Talk, query: :update?) do |context|
            ::Talks::Update.call(**context, position: position, speaker: speaker, dry_run: dry_run, **fields)
          end
        end
      end
    end
  end
end
