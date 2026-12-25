module Announcements
  # Finds the What's New entry a write means by its current name, for Update and Destroy. Madmin can give two entries
  # the same name, and then neither is changed, since either could be the one meant.
  class NamedEntry
    # @param name [String] ignoring case and extra spaces
    def initialize(name)
      @name = name.to_s.squish
    end

    # @return [Announcement, nil] the entry, or nil unless exactly one has the name
    def announcement
      matches.first if matches.one?
    end

    # @return [ApiWrite::Result, nil] why there is no announcement, or nil when there is one
    def refusal
      return if matches.one?
      return not_found if matches.empty?

      ::ApiWrite::Result.refused("What's New has #{matches.size} announcements named #{name}, so nothing was " \
                                 "changed. Give one of them another name in the admin dashboard first.")
    end

    private

    attr_reader :name

    def matches
      @matches ||= ::Announcement.named(name).to_a
    end

    def not_found
      ::ApiWrite::Result.refused("What's New has no announcement named #{name}. Use list_announcements to see the " \
                                 "names.", code: :not_found)
    end
  end
end
