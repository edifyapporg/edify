require "csv"

module Edify
  class Hymns
    # One hymn in the hymnbook. `song_title` is how the song form stores it, such as "The Morning Breaks #1".
    Hymn = ::Data.define(:number, :title) do
      def song_title
        "#{title} ##{number}"
      end
    end

    SEARCH_QUERY_LENGTH = (1..100)
    SEARCH_DEFAULT_LIMIT = 50
    # No maximum: the whole hymnbook is a few hundred short rows, small enough to answer in one response.
    SEARCH_MIN_LIMIT = 1
    HYMN_NUMBER_QUERY = /\A#?(\d+)\z/
    NUMBERED_TITLE = /\A(.*?)\s*#(\d+)\z/
    APOSTROPHES = /['’]/

    class << self
      attr_reader :database, :datalist

      def load!
        load_database!
        create_datalist!
      end

      def load_database!
        array = ::CSV.readlines(::Rails.root.join("lib/edify/db/hymns.txt"), :col_sep => "\t").map do |title, number|
          [number.to_i, title]
        end

        @database = array.sort
        @titles_by_number = @database.to_h
        @hymns = @database.map { |number, title| [Hymn.new(number: number, title: title), searchable(title)] }
        @hymns_by_searchable_title = @hymns.group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
      end

      # @param number [Integer]
      # @return [String, nil] the hymn as the song form stores it, such as "The Morning Breaks #1", or nil for a
      #   number that isn't a hymn
      def song_title(number)
        title = @titles_by_number[number]
        Hymn.new(number: number, title: title).song_title if title
      end

      # Hymns in number order. A query of digits, with or without a leading "#", finds the hymn with that number.
      # Any other query finds the hymns whose title has every one of its words, or the start of each, in any order,
      # ignoring case and punctuation, so "lord i would fol" finds "Lord, I Would Follow Thee". A query ending in a
      # number, as the song form stores a hymn ("Come, Follow Me #116"), finds only the hymn with that number, and only
      # if its title has those words.
      # @param query [String, nil] nil for every hymn
      # @param limit [Integer]
      # @return [Array<Hymn>]
      def search(query, limit:)
        query = query.to_s.squish
        words, number = search_terms(query)
        # A query of only punctuation, such as "#", has nothing to match.
        return [] if query.present? && !number && words.empty?

        matches = @hymns.filter_map do |hymn, searchable_title|
          next if number && hymn.number != number
          next unless words.all? { |word| searchable_title.include?(" #{word}") }

          hymn
        end
        # Capped at the count so a very large limit (beyond a machine integer) still works.
        matches.first([limit, matches.size].min)
      end

      # The hymns whose whole title is the one given, ignoring case and punctuation, so "how firm a foundation" finds
      # hymn 85. A title ending in a number, as the song form stores it ("How Firm a Foundation #85"), finds only the
      # hymn with that title and number. Only whole titles match: "How Firm a Foundation (arr. Smith)" finds nothing.
      # @param title [String]
      # @return [Array<Hymn>] none, one, or several when hymns share a title ("An Angel from on High" is 13 and 328)
      def titled(title)
        base, number = title.to_s.squish.match(NUMBERED_TITLE)&.captures
        hymns = @hymns_by_searchable_title.fetch(searchable(base || title), [])
        number ? hymns.select { |hymn| hymn.number == number.to_i } : hymns
      end

      def create_datalist!
        options_array = @hymns.map do |hymn, _searchable_title|
          ::ActionController::Base.helpers.content_tag(:option, nil, value: hymn.song_title)
        end

        @datalist = options_array.join("\n").html_safe
      end

      private

      # @return [Array(Array<String>, Integer), Array(Array<String>, nil)] the title words to match, and the number
      def search_terms(query)
        number = query[HYMN_NUMBER_QUERY, 1]
        return [[], number.to_i] if number

        base, number = query.match(NUMBERED_TITLE)&.captures
        [searchable(base || query).split, number&.to_i]
      end

      # Lowercase, without apostrophes, and with other punctuation as spaces, so "Lord, I" reads as "lord i" and
      # "I Can’t" as "i cant".
      def searchable(text)
        " #{text.downcase.gsub(APOSTROPHES, '').gsub(/[^[:alnum:]]+/, ' ').squish} "
      end
    end
  end
end
