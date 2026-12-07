module Members
  # Pauses, or ends a pause on, suggestions to invite one member to speak, for POST /api/v1/members/pause and the
  # pause_invitations MCP tool. The caller has already checked the write scope and MemberPolicy#update?, as pausing in
  # the web app needs.
  #
  # A paused member is left out of the stale speakers list (Members::StaleSpeakers) until the pause ends. The member is
  # named as search_members gives the name; a name matching no member, or several, is refused. The answer gives only the
  # member's name and pause date, never other member data (docs/api.md).
  class PauseInvitations
    # The furthest ahead a pause may end. The web app offers up to a year.
    LONGEST = 2.years

    # @param user [User] the leader pausing the invitations
    # @param member [Object] the member's name, as search_members gives it
    # @param paused_until [Date, nil] the last day of the pause, or nil to end the pause
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, member:, paused_until:, dry_run:, via:, client:)
      @user = user
      @member_name = member
      @paused_until = paused_until
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      return refused("member must be the member's name, as search_members gives it.") unless text?(member_name)

      error = date_error
      return refused(error) if error

      member, refusal = find_member
      return refusal if refusal

      before = pause(member)
      assign(member)
      return answer([], member) unless member.changed?
      return refused(member.errors.full_messages.to_sentence) unless member.valid?

      change = ::ApiWrite.change("update", "member_pause", before: before, after: pause(member))
      commit(member) unless dry_run
      answer([change], member)
    end

    private

    attr_reader :user, :member_name, :paused_until, :dry_run, :via, :client

    def date_error
      return if paused_until.nil?
      return "paused_until must be after today." unless paused_until > ::Date.current

      latest = ::Date.current + LONGEST
      "paused_until must be no later than #{latest.iso8601}." if paused_until > latest
    end

    # @return [Array(Member, nil), Array(nil, ApiWrite::Result)]
    def find_member
      name = member_name.squish
      matches = user.unit.visible_members_for(user).where("lower(name) = ?", name.downcase).limit(2).to_a
      return [matches.first, nil] if matches.one?

      if matches.empty?
        return [nil, refused("No member of the ward is named #{name}. Use search_members to see how the name is " \
                             "recorded.", code: :not_found)]
      end

      [nil, refused("More than one member is named #{name}, so a name can't choose between them. Pause the right " \
                    "one in Edify.")]
    end

    # Like the web app's buttons: a pause records who set it and when, and ending one clears all three. Ending a pause
    # that isn't in effect changes nothing.
    def assign(member)
      if paused_until
        member.assign_attributes(paused_until: paused_until, paused_on: ::Date.current, paused_by: user.id)
      elsif member.paused?
        member.assign_attributes(paused_until: nil, paused_on: nil, paused_by: nil)
      end
      # Setting the same pause again changes only when and by whom, so it isn't counted as a change.
      member.restore_attributes(%i[paused_on paused_by]) unless member.paused_until_changed?
    end

    # The member's name and the pause in effect, if any: all the answer shows of the member.
    def pause(member)
      { member: member.name, paused_until: member.paused? ? member.paused_until : nil }
    end

    def commit(member)
      member.save!
      ::ApiWrite.log(via: via, client: client, user: user, action: "update", record: member)
    end

    def answer(changes, member)
      ::ApiWrite::Result.new(body: { dry_run: dry_run, changes: changes, pause: pause(member) },
                             error: nil, code: nil, details: {})
    end

    def text?(value)
      value.is_a?(::String) && value.squish.present?
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
