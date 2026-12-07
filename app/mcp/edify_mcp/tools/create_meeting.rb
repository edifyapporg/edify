module EdifyMcp
  module Tools
    # The MCP counterpart of POST /api/v1/meetings, sharing Meetings::Create and its answer.
    class CreateMeeting < Tool
      tool_name "create_meeting"
      title "Create a meeting"
      description <<~DESC.squish
        Creates the ward's meeting on a date that has none yet, so its speakers and songs can be planned. Always ask the
        leader which kind of meeting it is (a fast Sunday is a testimony_meeting, and conferences have their own types)
        rather than guessing. The scheduler is the bishopric member responsible for finding its speakers: "me",
        "unassigned", or a bishopric member's name; left out, it is the leader when in the bishopric, otherwise
        unassigned. Only a bishopric or clerk role can choose it, so for a music leader leave it out. With dry_run true (the default) nothing is saved: show the leader the preview, and call again with
        dry_run false only after the leader confirms. A date that already has a meeting is refused.
      DESC
      input_schema(
        properties: {
          date: {
            type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$",
            description: "The meeting's date, as YYYY-MM-DD. Meetings are usually on Sundays."
          },
          meeting_type: {
            type: "string", enum: ::Meeting.meeting_types.keys,
            description: "The kind of meeting. Ask the leader; never assume sacrament_meeting."
          },
          scheduler: {
            type: "string",
            description: 'Who finds the speakers: "me", "unassigned", or a bishopric member\'s full name.'
          },
          dry_run: {
            type: "boolean", default: true,
            description: "true to preview without saving (the default); false to create the meeting."
          },
        },
        required: ["date", "meeting_type"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(date:, meeting_type:, server_context:, scheduler: nil, dry_run: true)
          arguments = { date: date, meeting_type: meeting_type, scheduler: scheduler, dry_run: dry_run }
          # change_scheduler? (bishopric, clerk) is narrower than create?, so it covers both.
          query = scheduler.nil? ? :create? : :change_scheduler?
          write(server_context, arguments, record: ::Meeting, query: query) do |context|
            ::Meetings::Create.call(**context, meeting_type: meeting_type, scheduler: scheduler, dry_run: dry_run)
          end
        end
      end
    end
  end
end
