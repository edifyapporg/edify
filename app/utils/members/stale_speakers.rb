module Members
  # Members who have not spoken in sacrament meeting for at least `months` months, or never have, with whoever has
  # waited longest first (those who have never spoken, then the oldest last talk). Shared by the API and the MCP
  # tool, so they give the same answer.
  #
  # A talk on a future meeting counts as the member's last talk, so someone already scheduled is not stale. Members
  # whose invitations are paused are left out, since they have asked not to be invited for now.
  class StaleSpeakers
    DEFAULT_MONTHS = 12
    MONTHS_RANGE = (1..120)
    DEFAULT_LIMIT = 25
    LIMIT_RANGE = (1..200)
    # The age groups clients see, by the Member#speaker_category each stands for. Leaders say "Primary", not "child".
    GROUPS = ::Member::AGE_GROUPS.invert.freeze
    # Between groups when a client asks for several, as in "deacons,gatherers_of_light".
    GROUP_SEPARATOR = ",".freeze
    # What a client may pass as `group`, for the API's error and the MCP tool's description.
    GROUP_HELP = "primary, youth or adult; a band: #{::Member::BANDS.keys.excluding('primary').join(', ')}; " \
                 "or a decade from 30s up, such as 70s. Separate several with commas, " \
                 "such as deacons,gatherers_of_light".freeze
    # What a client may pass as `gender`.
    GENDERS = ::Member.genders.keys.freeze

    # @param members [ActiveRecord::Relation<Member>] the roster to search, already scoped to what the user may see
    # @param months [Integer]
    # @param limit [Integer]
    # @param group [String, nil] one or more groups (see .valid_group?), separated by commas, or nil for everyone
    # @param gender [String, nil] one of GENDERS, or nil for both
    # @return [Array<Member>] each answering #name and #last_talk_date (nil if they have never spoken)
    def self.call(members:, months: DEFAULT_MONTHS, limit: DEFAULT_LIMIT, group: nil, gender: nil)
      new(members: members, months: months, limit: limit, group: group, gender: gender).call
    end

    # @param member [Member]
    # @return [String] the GROUPS key for the member's speaker category
    def self.group_of(member)
      member.age_group
    end

    # @param group [String, nil] as a client passed it
    # @return [Boolean] whether it names one or more groups: age groups (GROUPS) or bands (Member.band?)
    def self.valid_group?(group)
      return false unless group.is_a?(String)

      names = group.split(GROUP_SEPARATOR, -1)
      names.any? && names.all? { GROUPS.key?(it) || ::Member.band?(it) }
    end

    # Members of the gender asked for, in any of the groups asked for. A gender that no group asked for can include
    # (female deacons, say) leaves nobody, rather than being an error.
    # @param members [ActiveRecord::Relation<Member>]
    # @param group [String, nil] one or more groups (see .valid_group?), separated by commas, or nil for everyone
    # @param gender [String, nil] one of GENDERS, or nil for both
    # @return [ActiveRecord::Relation<Member>]
    def self.narrow(members, group:, gender:)
      members = group.split(GROUP_SEPARATOR).map { in_group(members, it) }.reduce(:or) if group
      gender ? members.where(gender: gender) : members
    end

    # @param name [String] an age group or a band
    def self.in_group(members, name)
      GROUPS.key?(name) ? members.in_speaker_category(GROUPS.fetch(name)) : members.in_band(name)
    end
    private_class_method :in_group

    def initialize(members:, months:, limit:, group: nil, gender: nil)
      raise ArgumentError, "months must be within #{MONTHS_RANGE}" unless MONTHS_RANGE.cover?(months)
      raise ArgumentError, "limit must be within #{LIMIT_RANGE}" unless LIMIT_RANGE.cover?(limit)
      raise ArgumentError, "group must be #{GROUP_HELP}" unless group.nil? || self.class.valid_group?(group)
      raise ArgumentError, "gender must be #{GENDERS.join(' or ')}" unless gender.nil? || GENDERS.include?(gender)

      @members = members
      @months = months
      @limit = limit
      @group = group
      @gender = gender
    end

    # @return [Array<Member>]
    def call
      roster = self.class.narrow(members, group: group, gender: gender)
      roster.with_last_talk_date
            .where("members.last_talk_date IS NULL OR members.last_talk_date < ?", spoken_before)
            .where("members.paused_until IS NULL OR members.paused_until <= ?", ::Date.current)
            .reorder(::Arel.sql("members.last_talk_date ASC NULLS FIRST, members.name ASC"))
            .limit(limit)
            .to_a
    end

    # Anyone whose last talk was before this date is stale.
    # @return [Date]
    def spoken_before
      months.months.ago.to_date
    end

    private

    attr_reader :members, :months, :limit, :group, :gender
  end
end
