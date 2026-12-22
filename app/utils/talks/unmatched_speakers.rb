module Talks
  # The speaker names on a unit's talks that link to no member, for the list_unmatched_speakers MCP tool. A talk links
  # to a member only when its speaker name is the member's name exactly (Talk#match_member), so history copied from
  # old programs ("Bro. Smith", "Jenny Smith", a misspelling) often links to no one, and those members look as if they
  # had never spoken. Some unmatched names are visitors, such as stake speakers, who are rightly linked to no one.
  #
  # Each name comes with its number of talks, its first and last meeting dates, and a few members it may mean.
  class UnmatchedSpeakers
    DEFAULT_LIMIT = 25
    LIMIT_RANGE = (1..100)
    LIKELY_MEMBERS_LIMIT = 3
    # Words in a program that give a title, not part of the person's name.
    TITLES = %w[bishop bro brother dr elder mr mrs ms pres president sis sister].freeze

    # @!attribute speaker [String] the name as the talks record it
    # @!attribute talks [Integer] how many of the unit's talks give that name and link to no member
    # @!attribute first_date [Date]
    # @!attribute last_date [Date]
    # @!attribute likely_members [Array<String>] names of members the speaker may be, best guesses first
    Speaker = ::Data.define(:speaker, :talks, :first_date, :last_date, :likely_members)

    # @param unit [Unit]
    # @param members [ActiveRecord::Relation<Member>] the members the leader may see, to suggest from
    # @param limit [Integer] most names to return
    def initialize(unit:, members:, limit: DEFAULT_LIMIT)
      @unit = unit
      @members = members
      @limit = limit
    end

    # @return [Array<Speaker>] the names with the most talks first, then the most recent
    def call
      unlinked.group(:speaker_name)
              .reorder(::Arel.sql("count(*) desc, max(meetings.date) desc, talks.speaker_name"))
              .limit(limit)
              .pluck(:speaker_name, ::Arel.sql("count(*)"), ::Arel.sql("min(meetings.date)"),
                     ::Arel.sql("max(meetings.date)"))
              .map do |name, count, first, last|
        Speaker.new(speaker: name, talks: count, first_date: first, last_date: last, likely_members: likely(name))
      end
    end

    # @return [Integer] how many different unmatched names the unit's talks give, however many #call returns
    def total_speakers
      unlinked.unscope(:order).distinct.count(:speaker_name)
    end

    # @return [Integer] how many of the unit's talks link to no member
    def total_talks
      unlinked.unscope(:order).count
    end

    private

    attr_reader :unit, :members, :limit

    # Joined to their meetings, through the unit.
    def unlinked
      unit.talks.where(member_id: nil)
    end

    # Members whose name holds every word of the speaker's name, leaving out titles and initials; failing that,
    # members whose last name is one of those words, since a program may give a nickname or only a last name.
    # @return [Array<String>]
    def likely(name)
      words = name.downcase.scan(/[[:alpha:]'-]+/).reject { |word| word.length < 2 || TITLES.include?(word) }
      return [] if words.empty?

      names = members.matching_name(words.join(" ")).alphabetized.limit(LIKELY_MEMBERS_LIMIT).pluck(:name)
      return names if names.any?

      members.where("lower(split_part(members.name, ',', 1)) in (?)", words)
             .alphabetized.limit(LIKELY_MEMBERS_LIMIT).pluck(:name)
    end
  end
end
