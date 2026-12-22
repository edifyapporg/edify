module Songs
  # Sets or clears a meeting's songs by type, for PUT /api/v1/meetings/:date/songs and the set_songs MCP tool (see
  # docs/api.md, "Writes"). The caller has already checked the write scope and SongPolicy, and parsed the date.
  #
  # Each type named takes a hymn number, a title, a list of them in program order, or nil (or an empty list) to remove
  # that type's songs; Songs::Titles turns them into the titles to store. Each song created or retitled in a
  # congregational type (Song::CONGREGATIONAL_TYPES) reports its hymn_match: "one", "none" or "several".
  #
  # A value replaces every song of its type; types left out stay as they are. Setting what is already there changes
  # nothing. A commit makes every change or none.
  class Update
    # @param user [User] the leader making the change
    # @param date [Date] the meeting's date
    # @param songs [Object] a Hash of song type to hymn number, title, a list of them, or nil; anything else is refused
    # @param dry_run [Boolean]
    # @param via [String] "api", "mcp" or "web", for the log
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
      error = ::Songs::Titles.shape_error(songs)
      return refused(error) if error

      meeting = user.unit.meetings.includes(:talks, :songs, :scheduler).find_by(date: date)
      return missing_meeting unless meeting

      resolved = ::Songs::Titles.new(songs)
      return refused(resolved.error) if resolved.error

      plan = Plan.new(meeting, resolved.titles, resolved.hymn_matches)
      dry_run ? plan.preview : commit(plan)
      ::ApiWrite::Result.answered(dry_run: dry_run, changes: plan.changes, meeting: meeting)
    end

    private

    attr_reader :user, :date, :songs, :dry_run, :via, :client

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

    # The changes that bring each named type's songs to its titles. Each change that creates or retitles a song of a
    # congregational type reports how its title matched the hymnbook.: keep the songs already titled so, retitle others
    # for the titles still wanted, create the rest, and remove any left over. Works on the meeting's loaded songs, so a
    # preview shows the meeting as it would be without saving anything. Songs have no stored order within a type yet,
    # so a list's order is not kept and the same titles in another order change nothing. Clients are asked to send
    # lists in program order, so keeping that order later adds a guarantee rather than changing one.
    class Plan
      attr_reader :changes, :saved

      # @param hymn_matches [Hash{String => String}] "one", "none" or "several", by title, for congregational types
      def initialize(meeting, titles, hymn_matches)
        @meeting = meeting
        @hymn_matches = hymn_matches
        @changes = []
        @steps = []
        @saved = []
        titles.each { |song_type, type_titles| plan(song_type, type_titles) }
      end

      # Applies the changes to the loaded songs only.
      def preview
        unload_removed
      end

      def commit
        steps.each do |action, song|
          action == "destroy" ? song.destroy! : song.save!
          saved << [action, song]
        end
        unload_removed
      end

      private

      # Takes removed songs out of the meeting's loaded songs, which the answer's meeting is serialized from. Songs
      # created or retitled are already there: build adds to the loaded songs, and a retitle changes the loaded song.
      def unload_removed
        steps.each { |action, song| meeting.songs.target.delete(song) if action == "destroy" }
      end

      attr_reader :meeting, :steps, :hymn_matches

      def plan(song_type, titles)
        current = meeting.songs.select { it.song_type == song_type }
        wanted = titles.dup
        kept = current.select { |song| (index = wanted.index(song.title)) && wanted.delete_at(index) }
        spare = current - kept
        wanted.each do |title|
          song = spare.shift
          song ? retitle(song, title) : create(song_type, title)
        end
        spare.each { remove(it) }
      end

      def retitle(song, title)
        before = ::SongSerializer.call(song)
        song.title = title
        record("update", song, before: before, after: ::SongSerializer.call(song), **hymn_match(song))
      end

      def create(song_type, title)
        song = meeting.songs.build(song_type: song_type, title: title)
        record("create", song, before: nil, after: ::SongSerializer.call(song), **hymn_match(song))
      end

      def remove(song)
        record("destroy", song, before: ::SongSerializer.call(song), after: nil)
      end

      # @return [Hash] the song's hymn_match for a congregational type, otherwise nothing
      def hymn_match(song)
        return {} unless ::Song::CONGREGATIONAL_TYPES.include?(song.song_type)

        { hymn_match: hymn_matches.fetch(song.title, "none") }
      end

      def record(action, song, before:, after:, **details)
        changes << ::ApiWrite.change(action, "song", before: before, after: after, **details)
        steps << [action, song]
      end
    end
  end
end
