module Songs
  # When a unit last sang each of some songs, for the hymn search (GET /api/v1/hymns and the search_hymns MCP tool).
  #
  # As in Songs::RecentlySung, prelude and postlude are left out, titles match whatever their capitalization or
  # spacing, and only meetings up to today count, so a hymn planned for a future meeting has not been sung yet. One
  # query covers every title.
  class LastSung
    # @param unit [Unit]
    # @param titles [Array<String>] song titles as Edify stores them, such as "How Firm a Foundation #85"
    def initialize(unit:, titles:)
      @dates = dates_for(unit, titles.map { normalize(it) }.uniq)
    end

    # @param title [String]
    # @return [Date, nil] the date of the last meeting up to today that sang it, or nil if none did
    def [](title)
      dates[normalize(title)]
    end

    private

    attr_reader :dates

    # Squish and downcase, in SQL as in #normalize.
    NORMALIZED_TITLE = "lower(regexp_replace(btrim(songs.title), '\\s+', ' ', 'g'))".freeze
    private_constant :NORMALIZED_TITLE

    def normalize(title)
      title.to_s.squish.downcase
    end

    # @return [Hash{String => Date}]
    def dates_for(unit, keys)
      return {} if keys.empty?

      unit.songs
          .where(meetings: { date: ..::Date.current })
          .where(song_type: ::Songs::RecentlySung::COUNTED_TYPES)
          .where("#{NORMALIZED_TITLE} IN (?)", keys)
          .reorder(nil)
          .group(::Arel.sql(NORMALIZED_TITLE))
          .maximum("meetings.date")
    end
  end
end
