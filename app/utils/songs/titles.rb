module Songs
  # Turns the songs a client sends, by type, into the titles to store, for Songs::Update. Each type takes a hymn number
  # (looked up in Edify::Hymns and stored as the song form stores it), a title, a list of them in program order for a
  # type with several songs, such as preludes, or nil (or an empty list) for no songs of that type.
  #
  # In a congregational type (Song::CONGREGATIONAL_TYPES), a title that is the whole title of exactly one hymn is stored
  # as the song form stores that hymn ("How Firm a Foundation #85"), and hymn_matches notes whether each such title
  # matched one hymn, none or several. Any other title, and every title of a musical number, prelude or postlude, is
  # stored as given, since those are often arrangements or not hymns at all.
  class Titles
    # A hymn number written as text, with or without a leading "#" and surrounding spaces: "85", "#85" or " #85 ".
    HYMN_NUMBER_PATTERN = /\A\s*#?(\d+)\s*\z/

    # @param songs [Object]
    # @return [String, nil] a message when songs isn't a Hash naming one or more song types and nothing else
    def self.shape_error(songs)
      types = ::Song.song_types.keys
      return "songs must name at least one of #{types.join(', ')}." unless songs.is_a?(::Hash) && songs.any?

      unknown = songs.keys.map(&:to_s) - types
      "songs can't include #{unknown.join(', ')}. Use #{types.join(', ')}." if unknown.any?
    end

    # @return [Hash{String => Array<String>}] the titles to store, by song type; an empty list removes the type's songs
    attr_reader :titles
    # @return [Hash{String => String}] "one", "none" or "several", by stored title, for congregational types
    attr_reader :hymn_matches
    # @return [String, nil] why the songs can't be stored, written for a person
    attr_reader :error

    # @param songs [Object] a Hash of song type to hymn number, title, a list of them, or nil; anything else is an error
    def initialize(songs)
      @titles = {}
      @hymn_matches = {}
      @error = self.class.shape_error(songs) || resolve(songs)
    end

    private

    # @return [String, nil] the first message refusing a value, or nil once every type's titles are resolved
    def resolve(songs)
      songs.each do |song_type, value|
        type_titles, error = titles_for(song_type, value)
        return error if error

        titles[song_type.to_s] = type_titles
      end
      nil
    end

    # @return [Array(Array<String>, nil), Array(nil, String)] the titles to store (none to remove), or nil and a message
    def titles_for(song_type, value)
      items = value.is_a?(::Array) ? value : [value].compact
      type_titles = items.map do |item|
        title, error = title_for(song_type, item)
        return [nil, error] if error

        title
      end
      [type_titles, nil]
    end

    # @return [Array(String, nil), Array(nil, String)] the title to store, or nil and a message
    def title_for(song_type, item)
      case item
      when ::Integer then hymn_title(song_type, item)
      when HYMN_NUMBER_PATTERN then hymn_title(song_type, item[HYMN_NUMBER_PATTERN, 1].to_i)
      when ::String
        title = item.squish
        return [nil, "#{song_type} can't include an empty title. Use null to remove its songs."] if title.empty?

        ::Song::CONGREGATIONAL_TYPES.include?(song_type.to_s) ? [matched_title(title), nil] : [title, nil]
      else
        [nil, "#{song_type} must be a hymn number, a title, a list of them, or null to remove its songs."]
      end
    end

    def hymn_title(song_type, number)
      title = ::Edify::Hymns.song_title(number)
      return [nil, "#{song_type}: #{number} isn't a hymn number. Give the song's title instead."] unless title

      hymn_matches[title] = "one"
      [title, nil]
    end

    # @return [String] the hymn's title as the song form stores it when the title names exactly one hymn, otherwise the
    #   title as given. Notes which it was in hymn_matches.
    def matched_title(title)
      hymns = ::Edify::Hymns.titled(title)
      stored = hymns.one? ? hymns.first.song_title : title
      hymn_matches[stored] = { 0 => "none", 1 => "one" }.fetch(hymns.size, "several")
      stored
    end
  end
end
