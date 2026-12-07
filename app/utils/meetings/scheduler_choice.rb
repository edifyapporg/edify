module Meetings
  # Turns the scheduler a client names into the bishopric member who will find a meeting's speakers, for
  # Meetings::Create and Meetings::Update. The scheduler is reminded when the meeting is short of speakers
  # (CheckMeetingsAndNotify), and those reminders go only to the bishopric, so only the bishopric can be named.
  class SchedulerChoice
    ME = "me".freeze
    UNASSIGNED = "unassigned".freeze

    # @param user [User] the leader making the request, who "me" names
    def initialize(user:)
      @user = user
    end

    # @param value [Object] ME, UNASSIGNED or a bishopric member's name, ignoring case
    # @return [Array(User, nil), Array(nil, String)] the scheduler (nil for unassigned), or nil and the message refusing
    #   the value
    def resolve(value)
      return [nil, message("scheduler must be text.")] unless value.is_a?(::String)

      wanted = value.strip
      return [nil, nil] if wanted.casecmp?(UNASSIGNED)
      return me if wanted.casecmp?(ME)

      named(wanted)
    end

    private

    attr_reader :user

    def me
      return [user, nil] if user.bishopric?

      [nil, message("Only bishopric members find speakers, so the scheduler can't be you.")]
    end

    def named(wanted)
      matches = candidates.select { it.name.casecmp?(wanted) }
      return [matches.first, nil] if matches.one?
      return [nil, message("No bishopric member is named #{wanted}.")] if matches.empty?

      [nil, "More than one bishopric member is named #{wanted}, so a name can't choose between them. Leave the " \
            "meeting unassigned and choose its scheduler in Edify."]
    end

    def candidates
      @candidates ||= user.unit.users.meeting_schedulers.alphabetical.to_a
    end

    def message(problem)
      choices = [(%("#{ME}") if user.bishopric?), %("#{UNASSIGNED}"), *candidates.map(&:name)].compact
      "#{problem} Use #{choices.to_sentence(last_word_connector: ' or ')}."
    end
  end
end
