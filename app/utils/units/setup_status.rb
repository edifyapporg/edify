module Units
  # How far a ward has come in setting up Edify, for the get_setup_status MCP tool: counts and dates only, never a
  # member's name or record. It tells an assistant helping a new ward what is still missing (members, history, future
  # meetings) and what needs tidying (possible duplicate members, speaker names that match no member).
  class SetupStatus
    # @param user [User] the leader asking, whose ward it reports on and whose settings decide which members count, as
    #   on the roster
    def initialize(user:)
      @user = user
      @unit = user.unit
    end

    # @return [Hash]
    def call
      { members: members, meetings: meetings, unmatched_speakers: unmatched_speakers }
    end

    private

    attr_reader :user, :unit

    def members
      {
        count: unit.visible_members_for(user).count,
        last_imported_on: unit.last_synced_on&.iso8601,
        possible_duplicates: ::Members::DuplicateFinder.call(unit).size,
      }
    end

    def meetings
      dates = unit.meetings.pick(::Arel.sql("count(*)"), ::Arel.sql("min(date)"), ::Arel.sql("max(date)"))
      {
        count: dates[0],
        first_date: dates[1]&.iso8601,
        last_date: dates[2]&.iso8601,
        past_without_talks: past.where(meeting_type: ::Meeting::TYPES_WITH_TALKS).where.missing(:talks).count,
        past_without_songs: past.where.not(meeting_type: ::Meeting::TYPES_PLANNED_ELSEWHERE).where.missing(:songs).count,
        future: unit.meetings.future.count,
      }
    end

    # The speaker names on talks that link to no member, as list_unmatched_speakers lists them.
    def unmatched_speakers
      ::Talks::UnmatchedSpeakers.new(unit: unit, members: unit.members).total_speakers
    end

    # Meetings up to and including today, as import_meetings takes them.
    def past
      unit.meetings.occurring_on_or_before(::Date.current)
    end
  end
end
