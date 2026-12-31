module EdifyMcp
  module Tools
    # Lays out the ward's coming Sundays at once, with Meetings::Plan. It has no API endpoint yet.
    class PlanMeetings < Tool
      DATE = { type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$" }.freeze
      MEETING_TYPE = { type: "string", enum: ::Meeting.meeting_types.keys }.freeze
      EXCEPTION = {
        type: "object",
        properties: {
          date: DATE.merge(description: "A Sunday in the range, as YYYY-MM-DD."),
          meeting_type: MEETING_TYPE.merge(description: "That Sunday's kind of meeting."),
        },
        required: ["date", "meeting_type"],
        additionalProperties: false,
      }.freeze

      tool_name "plan_meetings"
      title "Plan the coming Sundays"
      description <<~DESC.squish
        Creates the ward's meeting on every Sunday from one date to another that has none yet, up to
        #{::Meetings::Plan::MAX_SUNDAYS} Sundays at once, so the coming months can be planned. Every Sunday takes
        meeting_type, except those listed in exceptions with their own type. Meeting types are the leader's to say,
        and Edify infers none, so before calling ask the leader which Sundays differ from the usual: fast Sundays
        (testimony_meeting), stake, ward and general conference, the Primary program, and any others. The meetings
        get no scheduler; assign one to each later with update_meeting if the leader wants. A Sunday that already has
        a meeting is skipped and listed under skipped. Enter past meetings with import_meetings instead. With dry_run
        true (the default) nothing is saved: show the leader every date with its type, and call again with dry_run
        false only after the leader confirms.
      DESC
      input_schema(
        properties: {
          from: DATE.merge(description: "The first date of the range, today or later, as YYYY-MM-DD."),
          to: DATE.merge(description: "The last date of the range, as YYYY-MM-DD."),
          meeting_type: MEETING_TYPE.merge(
            description: "The kind of meeting for every Sunday not in exceptions, usually sacrament_meeting."
          ),
          exceptions: {
            type: "array", items: EXCEPTION, maxItems: ::Meetings::Plan::MAX_SUNDAYS,
            description: "The Sundays whose kind of meeting differs from meeting_type."
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["from", "to", "meeting_type"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(from:, to:, meeting_type:, server_context:, exceptions: [], dry_run: true)
          exceptions = exceptions.map { it.to_h.transform_keys(&:to_sym) }
          log_call(server_context, { from: from, to: to, meeting_type: meeting_type, exceptions: exceptions,
                                     dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Meeting, :create?)

          dates = [from, to, *exceptions.pluck(:date)]
          bad_date = dates.find { parse_date(it).nil? }
          return respond_with_error("#{bad_date} is not a real date. Use YYYY-MM-DD.") if bad_date

          result = recording_changes(server_context) do
            ::Meetings::Plan.call(
              user: user, from: parse_date(from), to: parse_date(to), meeting_type: meeting_type,
              exceptions: exceptions.map { it.merge(date: parse_date(it[:date])) }, dry_run: dry_run, via: "mcp",
              client: server_context.auth_info.client_id
            )
          end
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
