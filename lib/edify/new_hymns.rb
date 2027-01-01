require "nokogiri"

module Edify
  # Finds the songs on the Church's Hymns for Home and Church page that aren't in lib/edify/db/hymns.txt, and writes the
  # GitHub issue that reports them. Used by bin/new-hymns, which runs without Rails, so this uses only Nokogiri.
  class NewHymns
    # The page no longer lists hymns Edify already has, so it can't be trusted to show new ones either.
    class UnexpectedPageError < ::StandardError; end

    PAGE_URL = "https://www.churchofjesuschrist.org/study/music/hymns-for-home-and-church?lang=eng".freeze
    # Hymns for Home and Church numbers its songs from here. Lower numbers are the 1985 hymnbook's.
    FIRST_NUMBER = 1001
    PAGE_LINKS = 'a[href*="/hymns-for-home-and-church/"]'.freeze
    PAGE_ENTRY = /\A(\d+)\.\s*(.+)\z/
    # A line of hymns.txt, which is also how an issue lists each hymn.
    FILE_LINE = /^([^\t\n]+)\t(\d+)\r?$/

    # @param page [String] the HTML at PAGE_URL
    # @param known [String] the contents of hymns.txt
    # @param reported [Array<String>] the bodies of the issues already opened for new hymns
    def initialize(page:, known:, reported: [])
      @page = page
      @known = known
      @reported = reported
    end

    # @return [Hash{Integer => String}] titles by number, in number order, leaving out hymns already reported
    # @raise [UnexpectedPageError] when the page is missing a hymn that Edify has
    def hymns
      missing = known_numbers - page_hymns.keys
      if missing.any?
        raise UnexpectedPageError, "The page is missing #{missing.size} of the #{known_numbers.size} hymns Edify has " \
                                   "(#{missing.first(5).join(', ')}...). It may have changed or refused the request."
      end

      page_hymns.except(*known_numbers, *reported_numbers).sort.to_h
    end

    # @return [String, nil] the issue's body in Markdown, or nil when there is nothing new to report
    def issue_body
      return if hymns.empty?

      <<~MARKDOWN
        The Church's [Hymns for Home and Church page](#{PAGE_URL}) lists songs that aren't in Edify yet.

        Check the titles against the page, then add these tab-separated lines to `lib/edify/db/hymns.txt`:

        ```
        #{hymns.map { |number, title| "#{title}\t#{number}" }.join("\n")}
        ```

        Opened by the daily "New hymns check" workflow. It reports each hymn once, even if this issue is closed.
      MARKDOWN
    end

    private

    attr_reader :page, :known, :reported

    def page_hymns
      @page_hymns ||= ::Nokogiri::HTML(page).css(PAGE_LINKS).filter_map do |link|
        number, title = link.text.gsub(/[[:space:]]+/, " ").strip.match(PAGE_ENTRY)&.captures
        # hymns.txt has straight apostrophes, which are easier to type in the song form.
        [number.to_i, title.tr("‘’", "''")] if number && number.to_i >= FIRST_NUMBER
      end.to_h
    end

    def known_numbers
      @known_numbers ||= numbers_in(known).select { |number| number >= FIRST_NUMBER }
    end

    def reported_numbers
      reported.flat_map { |body| numbers_in(body) }
    end

    def numbers_in(text)
      text.scan(FILE_LINE).map { |_title, number| number.to_i }
    end
  end
end
