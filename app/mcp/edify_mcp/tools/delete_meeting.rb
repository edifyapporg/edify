module EdifyMcp
  module Tools
    # The MCP counterpart of DELETE /api/v1/meetings/:date, sharing Meetings::Destroy and its answer.
    class DeleteMeeting < Tool
      tool_name "delete_meeting"
      title "Delete a meeting"
      description <<~DESC.squish
        Deletes the ward's meeting on a date, with its songs; the preview lists the meeting and each song it would
        delete. A meeting with talks can't be deleted: remove its talks first with remove_talk, after the leader
        agrees. Only the bishopric and clerks can delete a meeting. With dry_run true (the default) nothing is deleted: show the
        leader the preview, and call again with dry_run false only after the leader confirms. A date with no meeting is
        refused.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: true, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(date:, server_context:, dry_run: true)
          write(server_context, { date: date, dry_run: dry_run }, record: ::Meeting, query: :destroy?) do |context|
            ::Meetings::Destroy.call(**context, dry_run: dry_run)
          end
        end
      end
    end
  end
end
