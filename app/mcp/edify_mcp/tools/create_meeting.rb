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
        unassigned. With dry_run true (the default) nothing is saved: show the leader the preview, and call again with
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
          log_call(server_context, { date: date, meeting_type: meeting_type, scheduler: scheduler, dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Meeting, :create?)

          parsed = parse_date(date)
          return respond_with_error("#{date} is not a real date. Use YYYY-MM-DD.") unless parsed

          result = ::Meetings::Create.call(
            user: user, date: parsed, meeting_type: meeting_type, scheduler: scheduler, dry_run: dry_run, via: "mcp",
            client: server_context.auth_info.client_id
          )
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
