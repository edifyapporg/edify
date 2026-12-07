module Meetings
  # Creates one meeting for a leader's unit, for POST /api/v1/meetings and the create_meeting MCP tool. The caller has
  # already checked the write scope and MeetingPolicy#create?, and parsed the date.
  #
  # There is no default meeting type, so a fast Sunday or a conference is never quietly made a sacrament meeting. A
  # meeting already on the date is refused, not updated: a second request, perhaps with another type, is almost
  # certainly a mistake.
  #
  # The scheduler is the bishopric member who finds speakers (see Meetings::SchedulerChoice). Left out, it follows the
  # web form: the caller when in the bishopric, otherwise unassigned, so a music leader creating a meeting for its hymns
  # doesn't become responsible for its speakers.
  class Create
    # @param user [User] the leader creating the meeting
    # @param date [Date]
    # @param meeting_type [Object] a Meeting.meeting_types name; anything else is refused
    # @param scheduler [Object] ME, UNASSIGNED, a bishopric member's name, or nil for the default
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, date:, meeting_type:, scheduler:, dry_run:, via:, client:)
      @user = user
      @date = date
      @meeting_type = meeting_type
      @scheduler = scheduler
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      return refused(meeting_type_message) unless ::Meeting.meeting_types.key?(meeting_type)

      existing = unit.meetings.find_by(date: date)
      return refused(existing_message(existing)) if existing

      scheduler_user, error = resolve_scheduler
      return refused(error) if error

      meeting = unit.meetings.new(date: date, meeting_type: meeting_type, scheduler: scheduler_user)
      return refused(meeting.errors.full_messages.to_sentence) unless meeting.valid?
      return refused(existing_message(unit.meetings.find_by!(date: date))) unless dry_run || save(meeting)

      ::ApiWrite::Result.answered(
        dry_run: dry_run,
        changes: [::ApiWrite.change("create", "meeting", before: nil, after: ::MeetingSerializer.attributes(meeting))],
        meeting: meeting
      )
    end

    private

    attr_reader :user, :date, :meeting_type, :scheduler, :dry_run, :via, :client

    def unit
      user.unit
    end

    # @return [Boolean] false when another request created a meeting on the same date first
    def save(meeting)
      meeting.save!
      ::ApiWrite.log(via: via, client: client, user: user, action: "create", record: meeting)
      true
    rescue ::ActiveRecord::RecordNotUnique
      false
    end

    # @return [Array(User, nil), Array(nil, String)] the scheduler, or nil and the message refusing the value
    def resolve_scheduler
      return [user.bishopric? ? user : nil, nil] if scheduler.nil?

      ::Meetings::SchedulerChoice.new(user: user).resolve(scheduler)
    end

    def meeting_type_message
      "meeting_type must be one of #{::Meeting.meeting_types.keys.join(', ')}. Ask which kind of meeting it is " \
        "rather than guessing."
    end

    def existing_message(meeting)
      "The ward already has a meeting on #{date.iso8601} (#{meeting.meeting_type}), and a ward has only one " \
        "meeting a day."
    end

    def refused(message)
      ::ApiWrite::Result.refused(message)
    end
  end
end
