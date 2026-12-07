module EdifyMcp
  module Tools
    # The MCP counterpart of POST /api/v1/meetings/:date/talks/:position/move, sharing Talks::Move and its answer.
    class MoveTalk < Tool
      tool_name "move_talk"
      title "Move a talk"
      description <<~DESC.squish
        Moves one talk to another place in the program of the ward's meeting on a date, as dragging a talk on the
        meeting page does; the talks in between shift one place to make room. Use it to reorder talks, such as putting
        a youth speaker first. Name the talk by its position and its current speaker, both as get_meeting shows them,
        and give the position it should move to. With dry_run true (the default) nothing is saved: show the leader the
        new order, and call again with dry_run false only after the leader confirms. It moves a talk only within its
        meeting. To move a talk to another meeting, add_talk with the same speaker, topic and purpose on the new date
        first, then remove_talk from the old one, so a stop partway leaves a duplicate rather than a lost talk; then
        move_talk on the new date if it shouldn't be last.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          position: POSITION_PROPERTY,
          speaker: CURRENT_SPEAKER_PROPERTY,
          new_position: {
            type: "integer", minimum: 1,
            description: "Where the talk should go, from 1 to the number of talks in the meeting."
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date", "position", "speaker", "new_position"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(date:, position:, speaker:, new_position:, server_context:, dry_run: true)
          arguments = { date: date, position: position, speaker: speaker, new_position: new_position, dry_run: dry_run }
          write(server_context, arguments, record: ::Talk, query: :move?) do |context|
            ::Talks::Move.call(**context, position: position, speaker: speaker, new_position: new_position,
                                          dry_run: dry_run)
          end
        end
      end
    end
  end
end
