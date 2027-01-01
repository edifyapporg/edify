module EdifyMcp
  module Tools
    # The MCP counterpart of POST /api/v1/meetings/:date/talks, sharing Talks::Add and its answer.
    class AddTalk < Tool
      tool_name "add_talk"
      title "Add a talk"
      description <<~DESC.squish
        Adds a speaker to the end of the program of the ward's meeting on a date. The meeting must exist; if it
        doesn't, ask the leader which kind of meeting it is and use create_meeting first. Adding a speaker already on
        the meeting changes nothing. A general_conference takes no talks, so adding one there is refused. The preview's member_match says whether the name matches one member of the ward,
        none, or several; if none or several, check the spelling with the leader, since a name several members share links only to the one still in the ward, if just one is. With dry_run true (the default)
        nothing is saved: show the leader the preview, and call again with dry_run false only after the leader
        confirms.
      DESC
      input_schema(
        properties: {
          date: MEETING_DATE_PROPERTY,
          speaker: { type: "string", minLength: 1, description: "The speaker's name, as Last, First." },
          topic: { type: "string", description: "The talk's topic, if known." },
          purpose: { type: "string", description: "Why this speaker, if notable, such as Youth Speaker." },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["date", "speaker"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(date:, speaker:, server_context:, topic: nil, purpose: nil, dry_run: true)
          arguments = { date: date, speaker: speaker, topic: topic, purpose: purpose, dry_run: dry_run }
          write(server_context, arguments, record: ::Talk, query: :create?) do |context|
            ::Talks::Add.call(**context, speaker: speaker, topic: topic, purpose: purpose, dry_run: dry_run)
          end
        end
      end
    end
  end
end
