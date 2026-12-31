module EdifyMcp
  module Tools
    # Lists recent changes to the ward's meetings, talks and songs, with Meetings::Changes. It has no API endpoint yet.
    class ListChanges < Tool
      DEFAULT_LIMIT = 50
      LIMIT_RANGE = (1..200)
      TIME_PATTERN = "^\\d{4}-\\d{2}-\\d{2}(T\\d{2}:\\d{2}:\\d{2}(Z|[+-]\\d{2}:\\d{2}))?$".freeze

      tool_name "list_changes"
      title "List recent changes to meetings"
      description <<~DESC.squish
        Lists changes to the ward's meetings and to their talks and songs, newest first: what changed, when, and who
        changed it. Each has changed_at (in UTC: tell the leader the local time), changed_by (the leader's name, or
        null if not known), via (web for Edify's website, mcp for a connected app such as this one, api for a script)
        and app (a connected app's name, or null). action is create, update or destroy, and record is meeting, talk or
        song. date is the meeting's date, and name is the talk's speaker or the song's title. before and after give
        only the details that changed: before is null for something created, and after for something deleted. A talk
        moved to another meeting shows date in both. Use it to answer "What changed since Sunday?", "Who moved this
        talk?" or "What did you just change?". It covers the last 7 days unless since is given. Changes to members
        aren't included, and none from before December 31, 2026 are on record. total counts every match, beyond the
        limit. It can't undo a change, but before shows what to put back with the other tools, if the leader asks. It
        needs a bishopric or clerk role.
      DESC
      input_schema(
        properties: {
          since: {
            type: "string", pattern: TIME_PATTERN,
            description: "Only changes made since then: a date as YYYY-MM-DD, from its start in UTC, or a time with " \
                         "the leader's UTC offset, such as 2027-01-03T00:00:00-07:00 for today or since a certain " \
                         "hour. Default 7 days ago."
          },
          date: {
            type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$",
            description: "Only changes to the meeting on this date, as YYYY-MM-DD, including talks moved to it or " \
                         "away from it. Omit for every meeting."
          },
          limit: {
            type: "integer", minimum: LIMIT_RANGE.min, maximum: LIMIT_RANGE.max,
            description: "Most changes to return. Default #{DEFAULT_LIMIT}."
          },
        },
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, since: nil, date: nil, limit: DEFAULT_LIMIT)
          log_call(server_context, { since: since, date: date, limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, :history, :index?)

          start = since ? parse_time(since) : ::Meetings::Changes::DEFAULT_PERIOD.ago
          return respond_with_error("#{since} is not a real date or time.") unless start

          meeting_date = date && parse_date(date)
          return respond_with_error("#{date} is not a real date. Use YYYY-MM-DD.") if date && meeting_date.nil?

          changes = ::Meetings::Changes.new(unit: user.unit, since: start, date: meeting_date).call
          respond_with(since: start.utc.iso8601, date: meeting_date, limit: limit, total: changes.size,
                       changes: changes.first(limit).map { ::ChangeSerializer.call(it) })
        end

        private

        # @param value [String] a date, or a time with its UTC offset
        # @return [Time, nil]
        def parse_time(value)
          value.include?("T") ? ::Time.iso8601(value) : parse_date(value)&.in_time_zone
        rescue ::ArgumentError
          nil
        end
      end
    end
  end
end
