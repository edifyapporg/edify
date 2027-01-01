module Members
  # Finds the one member a typed name means, when names may be typed as the roster has them ("Smith, Jane Ann") or as
  # they are said ("Jane Smith", "Sister Jane Smith"). Every word of the name, after any title, must be a word of the
  # member's name; a single letter stands for a word it begins. A name that fits several members means the one it gives
  # in full, if there is one. Otherwise, or with only one word, it means no one: a wrong match is worse than none.
  class NameMatcher
    # Titles a name starts with. Some are also last names, so one later in the name ("Jane Bishop") or followed by a
    # comma ("Bishop, Jane") is part of it.
    LEADING_TITLES = /\A\s*(?:(?:#{::Talks::UnmatchedSpeakers::TITLES.join('|')})\.?\s+)+/i

    # @param members [Enumerable<Member>]
    def initialize(members)
      @words_by_member = members.index_with { words(it.name) }
      @members_by_word = @words_by_member.each_with_object({}) do |(member, member_words), index|
        member_words.uniq.each { (index[it] ||= []) << member }
      end
    end

    # @param name [String]
    # @return [Member, nil]
    def match(name)
      typed = words(name.to_s.sub(LEADING_TITLES, ""))
      whole, initials = typed.partition { it.length > 1 }
      return if typed.length < 2 || whole.empty?

      found = whole.map { members_by_word.fetch(it, []) }.reduce(:&)
      found = found.select { |member| initials.all? { |initial| begins_a_word?(member, initial) } }
      return found.first if found.one?

      in_full = found.select { words_by_member[it].sort == typed.sort }
      in_full.first if in_full.one?
    end

    private

    attr_reader :words_by_member, :members_by_word

    def begins_a_word?(member, initial)
      words_by_member[member].any? { it.start_with?(initial) }
    end

    # Without accents or capitals, and with a hyphenated name's parts apart.
    # @return [Array<String>]
    def words(name)
      ::ActiveSupport::Inflector.transliterate(name).downcase.scan(/[a-z']+/)
    end
  end
end
