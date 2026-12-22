module Meetings
  # Creates a meeting on every Sunday in a range that has none yet, for the plan_meetings MCP tool, so a leader can lay
  # out the coming months at once. The caller has already checked the write scope and MeetingPolicy#create?, and parsed
  # the dates.
  #
  # Every Sunday takes the meeting type given, except the Sundays given their own type. Meeting types are the leader's
  # to say, so nothing is inferred: not a fast Sunday, not a conference.
  #
  # The meetings get no scheduler: choosing who finds each meeting's speakers is left to the leaders, and until then a
  # meeting's reminders go to every leader who schedules speakers. A Sunday that already has a meeting is skipped, not
  # refused, so planning the same range again changes nothing.
  class Plan
    # The most Sundays one plan covers, so a leader can read the whole preview: half a year.
    MAX_SUNDAYS = 26

    # @param user [User] the leader planning the meetings
    # @param from [Date] the first date of the range, today or later
    # @param to [Date] the last date of the range
    # @param meeting_type [Object] a Meeting.meeting_types name, for every Sunday not in exceptions
    # @param exceptions [Object] an Array of Hashes, each with a Sunday's date (Date) and its meeting_type
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, from:, to:, meeting_type:, exceptions:, dry_run:, via:, client:)
      @user = user
      @from = from
      @to = to
      @meeting_type = meeting_type
      @exceptions = exceptions
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      error = range_error || type_error(meeting_type) || exceptions_error
      return refused(error) if error

      existing = unit.meetings.where(date: sundays).index_by(&:date)
      to_create = sundays.reject { existing.key?(it) }.map do |date|
        unit.meetings.new(date: date, meeting_type: types_by_date.fetch(date, meeting_type))
      end
      return conflict unless dry_run || save(to_create)

      answer(to_create, existing.values.sort_by(&:date))
    end

    private

    attr_reader :user, :from, :to, :meeting_type, :exceptions, :dry_run, :via, :client

    def unit
      user.unit
    end

    # @return [Array<Date>]
    def sundays
      @sundays ||= (from..to).select(&:sunday?)
    end

    # @return [Hash{Date => String}]
    def types_by_date
      exceptions.to_h { [it[:date], it[:meeting_type]] }
    end

    def range_error
      return "from must be today or later. Enter past meetings with import_meetings." if from < ::Date.current
      return "to must not be before from." if to < from
      return "The range has no Sunday." if sundays.empty?
      return if sundays.size <= MAX_SUNDAYS

      "The range has #{sundays.size} Sundays, and one plan takes at most #{MAX_SUNDAYS}. Split it into shorter ranges."
    end

    def type_error(type)
      return if ::Meeting.meeting_types.key?(type)

      "meeting_type must be one of #{::Meeting.meeting_types.keys.join(', ')}. Ask the leader which kind of meeting " \
        "each Sunday is rather than guessing."
    end

    def exceptions_error
      exceptions.each do |exception|
        date = exception[:date]
        return "#{date.iso8601} is not a Sunday." unless date.sunday?
        return "#{date.iso8601} is outside the range #{from.iso8601} to #{to.iso8601}." unless date.between?(from, to)

        error = type_error(exception[:meeting_type])
        return error if error
      end
      duplicate = exceptions.map { it[:date] }.tally.find { |_, count| count > 1 }&.first
      "#{duplicate.iso8601} is given more than once in exceptions." if duplicate
    end

    # @return [Boolean] false when another request created a meeting on one of the dates first
    def save(meetings)
      ::Meeting.transaction { meetings.each(&:save!) }
      meetings.each { ::ApiWrite.log(via: via, client: client, user: user, action: "create", record: it) }
      true
    rescue ::ActiveRecord::RecordNotUnique, ::ActiveRecord::RecordInvalid
      false
    end

    def answer(created, skipped)
      body = {
        dry_run: dry_run,
        meetings: created.map { summary(it) },
        skipped: skipped.map { summary(it) },
      }
      ::ApiWrite::Result.new(body: body, error: nil, code: nil, details: {})
    end

    def summary(meeting)
      { date: meeting.date.iso8601, meeting_type: meeting.meeting_type }
    end

    def conflict
      refused("Another change created a meeting on one of these dates while this one was saving, so nothing was " \
              "saved. Preview the plan again.", code: :conflict)
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
