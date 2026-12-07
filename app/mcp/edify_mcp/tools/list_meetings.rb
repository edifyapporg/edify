module EdifyMcp
  module Tools
    # The MCP counterpart of GET /api/v1/meetings, answering with the same range rules and serializer.
    class ListMeetings < Tool
      DATE = { type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$" }.freeze

      tool_name "list_meetings"
      title "List meetings"
      description <<~DESC.squish
        Lists the ward's meetings between two dates, earliest first. Each gives the date, the meeting type, the
        scheduler (the bishopric member responsible for finding its speakers) by name, the speakers' names in program
        order, and the songs in program order with their types. Without dates it lists today through
        #{::Meeting::DEFAULT_LISTING_DAYS} days from today; a range may span at most #{::Meeting::MAX_LISTING_DAYS}
        days. Use it to plan across several Sundays, such as finding which meetings still need speakers or hymns, or
        which Sundays have no meeting yet. Use get_meeting for one meeting's contributors, and for each talk's purpose
        and topic.
      DESC
      input_schema(
        properties: {
          from: DATE.merge(description: "First date to include, as YYYY-MM-DD. Default today."),
          to: DATE.merge(
            description: "Last date to include, as YYYY-MM-DD. Default #{::Meeting::DEFAULT_LISTING_DAYS} days " \
                         "after from."
          ),
        },
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, from: nil, to: nil)
          log_call(server_context, { from: from, to: to })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Meeting, :index?)

          [from, to].compact.each do |value|
            return respond_with_error("#{value} is not a real date. Use YYYY-MM-DD.") unless parse_date(value)
          end
          from = from ? parse_date(from) : ::Date.current
          to = to ? parse_date(to) : from + ::Meeting::DEFAULT_LISTING_DAYS
          error = ::Meeting.listing_range_error(from, to)
          return respond_with_error(error) if error

          meetings = user.unit.meetings.listed_between(from, to)
          respond_with(from: from, to: to, meetings: meetings.map { ::MeetingSummarySerializer.call(it) })
        end
      end
    end
  end
end
