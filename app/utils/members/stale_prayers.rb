module Members
  # Members who have not prayed in sacrament meeting for at least `months` months, or have no prayer on record, with
  # whoever has waited longest first, for the list_stale_prayers MCP tool. A prayer planned for a future meeting counts,
  # so someone already asked is not listed.
  #
  # Prayers are names typed on a meeting, not linked to members as talks are, so NameMatcher decides whose each one is.
  # A prayer whose name it can't place may belong to someone listed, so #unmatched gives the recent ones.
  class StalePrayers
    DEFAULT_MONTHS = StaleSpeakers::DEFAULT_MONTHS
    MONTHS_RANGE = StaleSpeakers::MONTHS_RANGE
    DEFAULT_LIMIT = StaleSpeakers::DEFAULT_LIMIT
    LIMIT_RANGE = StaleSpeakers::LIMIT_RANGE
    # Primary children are seldom asked to pray in sacrament meeting, so they are listed only when asked for.
    DEFAULT_GROUP = "youth,adult".freeze
    UNMATCHED_LIMIT = 25

    # @!attribute last_prayer_date [Date, nil] nil when no prayer is on record
    Entry = ::Data.define(:member, :last_prayer_date)
    # @!attribute name [String] as typed on the meeting
    # @!attribute last_date [Date] the latest meeting that gives it
    Unmatched = ::Data.define(:name, :last_date)

    # @param unit [Unit]
    # @param members [ActiveRecord::Relation<Member>] the unit's members the leader may see
    # @param months [Integer]
    # @param limit [Integer]
    # @param group [String] as StaleSpeakers takes it
    # @param gender [String, nil] as StaleSpeakers takes it
    def initialize(unit:, members:, months: DEFAULT_MONTHS, limit: DEFAULT_LIMIT, group: DEFAULT_GROUP,
                   gender: nil)
      @unit = unit
      @members = members
      @months = months
      @limit = limit
      @group = group
      @gender = gender
    end

    # @return [Array<Entry>]
    def call
      entries = StaleSpeakers.narrow(members, group: group, gender: gender).map do |member|
        Entry.new(member: member, last_prayer_date: last_dates_by_member[member.id])
      end
      entries.select { it.last_prayer_date.nil? || it.last_prayer_date < prayed_before }
             .sort_by { [it.last_prayer_date || ::Date.new(0), it.member.name] }.first(limit)
    end

    # Anyone whose last prayer was before this date is listed.
    # @return [Date]
    def prayed_before
      months.months.ago.to_date
    end

    # The first meeting with a prayer on record. Nothing is known of prayers before it.
    # @return [Date, nil]
    def on_record_since
      prayers.map(&:last).min
    end

    # Names on prayers since #prayed_before that can't be placed, latest first. Names of members who have moved out are
    # left out, since they can't be anyone listed.
    # @return [Array<Unmatched>]
    def unmatched
      everyone = NameMatcher.new(unit.members)
      recent = last_dates_by_name.select { |_name, date| date >= prayed_before }
      unplaced = recent.reject { |name, _date| matcher.match(name) || everyone.match(name) }
      unplaced.map { |name, date| Unmatched.new(name: name, last_date: date) }
              .sort_by { [-it.last_date.jd, it.name] }.first(UNMATCHED_LIMIT)
    end

    private

    attr_reader :unit, :members, :months, :limit, :group, :gender

    # @return [Array<Array(String, Date)>] each prayer's name and meeting date
    def prayers
      @prayers ||= unit.meetings.pluck(:date, :opening_prayer_name, :closing_prayer_name).flat_map do |date, *names|
        names.compact_blank.map { [it.squish, date] }
      end
    end

    def last_dates_by_name
      @last_dates_by_name ||= latest(prayers)
    end

    def last_dates_by_member
      @last_dates_by_member ||= latest(
        last_dates_by_name.filter_map { |name, date| matcher.match(name)&.then { |member| [member.id, date] } }
      )
    end

    # @param pairs [Enumerable<Array(Object, Date)>]
    # @return [Hash{Object => Date}] the latest date given with each key
    def latest(pairs)
      pairs.each_with_object({}) { |(key, date), dates| dates[key] = [dates[key], date].compact.max }
    end

    # Matches against everyone the leader sees, not only the group asked for, so a name two members share is never
    # taken for the one in the group.
    def matcher
      @matcher ||= NameMatcher.new(members)
    end
  end
end
