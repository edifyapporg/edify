module Songs
  # Sets or clears a meeting's songs by type, for PUT /api/v1/meetings/:date/songs and the set_songs MCP tool (see
  # docs/api.md, "Writes"). The caller has already checked the write scope and SongPolicy, and parsed the date.
  #
  # Each type named takes a hymn number (looked up in Edify::Hymns and stored as the song form stores it), a title
  # (stored as given, since musical numbers and preludes are often not hymns), or nil to remove that type's songs. A
  # value replaces every song of its type; types left out stay as they are. Setting what is already there changes
  # nothing. A commit makes every change or none.
  class Update
    HYMN_NUMBER_PATTERN = /\A\d+\z/

    # @param user [User] the leader making the change
    # @param date [Date] the meeting's date
    # @param songs [Object] a Hash of song type to hymn number, title or nil; anything else is refused
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, date:, songs:, dry_run:, via:, client:)
      @user = user
      @date = date
      @songs = songs
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      error = songs_error
      return refused(error) if error

      meeting = user.unit.meetings.includes(:talks, :songs, :scheduler).find_by(date: date)
      return missing_meeting unless meeting

      titles = {}
      songs.each do |song_type, value|
        title, error = title_for(song_type, value)
        return refused(error) if error

        titles[song_type.to_s] = title
      end

      plan = Plan.new(meeting, titles)
      dry_run ? plan.preview : commit(plan)
      ::ApiWrite::Result.answered(dry_run: dry_run, changes: plan.changes, meeting: meeting)
    end

    private

    attr_reader :user, :date, :songs, :dry_run, :via, :client

    def songs_error
      types = ::Song.song_types.keys
      return "songs must name at least one of #{types.join(', ')}." unless songs.is_a?(::Hash) && songs.any?

      unknown = songs.keys.map(&:to_s) - types
      "songs can't include #{unknown.join(', ')}. Use #{types.join(', ')}." if unknown.any?
    end

    # @return [Array(String, nil), Array(nil, String)] the title to store (nil to remove), or nil and a message
    def title_for(song_type, value)
      case value
      when nil then [nil, nil]
      when ::Integer then hymn_title(song_type, value)
      when HYMN_NUMBER_PATTERN then hymn_title(song_type, value.to_i)
      when ::String
        title = value.squish
        title.empty? ? [nil, "#{song_type} must be a hymn number or a title. Use null to remove it."] : [title, nil]
      else
        [nil, "#{song_type} must be a hymn number, a title, or null to remove it."]
      end
    end

    def hymn_title(song_type, number)
      title = ::Edify::Hymns.song_title(number)
      title ? [title, nil] : [nil, "#{song_type}: #{number} isn't a hymn number. Give the song's title instead."]
    end

    def commit(plan)
      ::Song.transaction { plan.commit }
      plan.saved.each do |action, song|
        ::ApiWrite.log(via: via, client: client, user: user, action: action, record: song)
      end
    end

    def missing_meeting
      refused("The ward has no meeting on #{date.iso8601}. Create the meeting first, with its meeting type.",
              code: :not_found)
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end

    # The changes that bring each named type's songs to its title: keep a song already titled so, retitle one,
    # create one, or remove the rest. Works on the meeting's loaded songs, so a preview shows the meeting as it would
    # be without saving anything.
    class Plan
      attr_reader :changes, :saved

      def initialize(meeting, titles)
        @meeting = meeting
        @changes = []
        @steps = []
        @saved = []
        titles.each { |song_type, title| plan(song_type, title) }
      end

      # Applies the changes to the loaded songs only.
      def preview
        steps.each { |action, song| meeting.songs.target.delete(song) if action == "destroy" }
      end

      def commit
        steps.each do |action, song|
          action == "destroy" ? song.destroy! : song.save!
          saved << [action, song]
        end
      end

      private

      attr_reader :meeting, :steps

      def plan(song_type, title)
        current = meeting.songs.select { it.song_type == song_type }
        kept = title && (current.find { it.title == title } || current.first)
        kept ? keep(kept, title) : (create(song_type, title) if title)
        (current - [kept]).each { remove(it) }
      end

      def keep(song, title)
        return if song.title == title

        before = ::SongSerializer.call(song)
        song.title = title
        record("update", song, before: before, after: ::SongSerializer.call(song))
      end

      def create(song_type, title)
        song = meeting.songs.build(song_type: song_type, title: title)
        record("create", song, before: nil, after: ::SongSerializer.call(song))
      end

      def remove(song)
        record("destroy", song, before: ::SongSerializer.call(song), after: nil)
      end

      def record(action, song, before:, after:)
        changes << ::ApiWrite.change(action, "song", before: before, after: after)
        steps << [action, song]
      end
    end
  end
end
