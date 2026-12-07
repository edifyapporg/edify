module EdifyMcp
  module Tools
    # The MCP counterpart of DELETE /api/v1/meetings/:date/talks/:position, sharing Talks::Remove and its answer.
    class RemoveTalk < Tool
      tool_name "remove_talk"
      title "Remove a talk"
      description <<~DESC.squish
        Deletes one talk from the ward's meeting on a date; the talks after it move up one place. Name the talk by its
        position and its current speaker, both as get_meeting shows them. With dry_run true (the default) nothing is
        deleted: show the leader the preview, and call again with dry_run false only after the leader confirms that
        this talk should be deleted. When moving a talk to another meeting, add it there with add_talk first, and remove
        it here only after that is saved.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          position: POSITION_PROPERTY,
          speaker: CURRENT_SPEAKER_PROPERTY,
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date", "position", "speaker"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: true, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(date:, position:, speaker:, server_context:, dry_run: true)
          arguments = { date: date, position: position, speaker: speaker, dry_run: dry_run }
          write(server_context, arguments, record: ::Talk, query: :destroy?) do |context|
            ::Talks::Remove.call(**context, position: position, speaker: speaker, dry_run: dry_run)
          end
        end
      end
    end
  end
end
