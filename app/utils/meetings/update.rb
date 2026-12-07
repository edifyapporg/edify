module Meetings
  # Changes an existing meeting's type, scheduler or contributors, for PATCH /api/v1/meetings/:date and the
  # update_meeting MCP tool. The caller has already checked the write scope and MeetingPolicy#update?, plus
  # MeetingPolicy#change_scheduler? when a scheduler is given, and parsed the date. (In the web app anyone in the unit
  # may set the contributors, but only roles that can change a meeting can hold a token that writes, so the API needs
  # no separate check for them.)
  #
  # Only the fields given change. A contributor given as nil or blank text is cleared. A request that would change
  # nothing succeeds with no changes. The date can't change here: talks and songs take their date from the meeting, so
  # moving one is a bigger change than this.
  class Update
    # The fields a request may give: the meeting type, the scheduler, and each contributor by its API name.
    FIELDS = [:meeting_type, :scheduler, *::Meeting::CONTRIBUTOR_FIELDS.keys].freeze

    # @param user [User] the leader making the change
    # @param date [Date]
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @param fields [Hash] any of FIELDS
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, date:, dry_run:, via:, client:, **fields)
      unknown = fields.keys - FIELDS
      raise ::ArgumentError, "unknown fields: #{unknown.join(', ')}" if unknown.any?

      @user = user
      @date = date
      @dry_run = dry_run
      @via = via
      @client = client
      @fields = fields
    end

    def call
      meeting = user.unit.meetings.includes(:talks, :songs, :scheduler).find_by(date: date)
      return missing_meeting unless meeting

      before = details(meeting)
      error = assign(meeting)
      return refused(error) if error
      return refused(meeting.errors.full_messages.to_sentence) unless meeting.valid?
      return answer([], meeting) unless meeting.changed?

      change = ::ApiWrite.change("update", "meeting", before: before, after: details(meeting))
      commit(meeting) unless dry_run
      answer([change], meeting)
    end

    private

    attr_reader :user, :date, :dry_run, :via, :client, :fields

    # @return [String, nil] why a field can't be used, or nil once every field given is assigned
    def assign(meeting)
      if fields.key?(:meeting_type)
        return meeting_type_message unless ::Meeting.meeting_types.key?(fields[:meeting_type])

        meeting.meeting_type = fields[:meeting_type]
      end
      if fields.key?(:scheduler)
        scheduler, error = ::Meetings::SchedulerChoice.new(user: user).resolve(fields[:scheduler])
        return error if error

        meeting.scheduler = scheduler
      end
      assign_contributors(meeting)
    end

    def assign_contributors(meeting)
      ::Meeting::CONTRIBUTOR_FIELDS.each do |field, attribute|
        next unless fields.key?(field)

        value = fields[field]
        return "#{field} must be a name, or null to clear it." unless value.nil? || value.is_a?(::String)

        meeting.public_send(:"#{attribute}=", value&.squish.presence)
      end
      nil
    end

    # The meeting's own fields and contributors, without its program: what the change shows before and after.
    def details(meeting)
      ::MeetingSerializer.attributes(meeting).merge(contributors: ::MeetingSerializer.contributors(meeting))
    end

    def commit(meeting)
      meeting.save!
      ::ApiWrite.log(via: via, client: client, user: user, action: "update", record: meeting)
    end

    def answer(changes, meeting)
      ::ApiWrite::Result.answered(dry_run: dry_run, changes: changes, meeting: meeting)
    end

    def missing_meeting
      refused("The ward has no meeting on #{date.iso8601}. Create it first with its meeting type.", code: :not_found)
    end

    def meeting_type_message
      "meeting_type must be one of #{::Meeting.meeting_types.keys.join(', ')}."
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
