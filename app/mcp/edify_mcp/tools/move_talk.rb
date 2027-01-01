module EdifyMcp
  module Tools
    # The MCP counterpart of POST /api/v1/meetings/:date/talks/:position/move, sharing Talks::Move and its answer.
    class MoveTalk < Tool
      tool_name "move_talk"
      title "Move a talk"
      description <<~DESC.squish
        Moves one talk to another place in the program of the ward's meeting on a date, or to the ward's meeting on
        another date. Within a meeting the talks in between shift one place, as dragging a talk on the meeting page
        does; use it to reorder talks, such as putting a youth speaker first. With new_date the talk moves to that
        meeting, with its speaker, topic and purpose, at new_position or at the end, all at once; the meeting must
        already exist, and a speaker who already has a talk there is refused, as is moving to a general_conference, which
        takes no talks. Name the talk by its position and its
        current speaker, both as get_meeting shows them. With dry_run true (the default) nothing is saved: show the
        leader the result, and call again with dry_run false only after the leader confirms. The answer's meeting is the
        one the talk ends up in.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          position: POSITION_PROPERTY,
          speaker: CURRENT_SPEAKER_PROPERTY,
          new_position: {
            type: "integer", minimum: 1,
            description: "Where the talk should go in its program. Within a meeting it is required, from 1 to the " \
                         "number of talks; with new_date it is optional, from 1 to one past the talks there, and " \
                         "left out puts the talk last."
          },
          new_date: MEETING_DATE_PROPERTY.merge(
            description: "The date of the ward's meeting to move the talk to, as YYYY-MM-DD. Leave it out to move " \
                         "the talk within its meeting."
          ),
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date", "position", "speaker"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(date:, position:, speaker:, server_context:, new_position: nil, new_date: nil, dry_run: true)
          arguments = { date: date, position: position, speaker: speaker, new_position: new_position,
                        new_date: new_date, dry_run: dry_run }
          write(server_context, arguments, record: ::Talk, query: :move?) do |context|
            parsed_date = new_date && parse_date(new_date)
            if new_date && !parsed_date
              next ::ApiWrite::Result.refused("#{new_date} is not a real date. Use YYYY-MM-DD.")
            end

            ::Talks::Move.call(**context, position: position, speaker: speaker, new_position: new_position,
                                          new_date: parsed_date, dry_run: dry_run)
          end
        end
      end
    end
  end
end
