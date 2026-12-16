module Talks
  # The base for Talks::Add, Talks::Update, Talks::Move and Talks::Remove, which change a meeting's talks for the API's
  # talk endpoints and the MCP talk tools (docs/api.md, "Writes"); the web moves talks between meetings through
  # Talks::Move too. The caller has already checked the write scope and TalkPolicy, and parsed the date.
  #
  # The API returns no ids, so a talk is found by its position in the meeting's program. Positions shift when a talk is
  # removed or moved, so changing, moving or removing one also needs its current speaker's name; a different speaker
  # means the client is working from a stale view, and the change is refused as a conflict.
  class Write
    # @param user [User] the leader making the change
    # @param date [Date] the meeting's date
    # @param dry_run [Boolean]
    # @param via [String] "api", "mcp" or "web", for the log
    # @param client [String] the API token or OAuth app the request came through, or "web", for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, date:, dry_run:, via:, client:)
      @user = user
      @date = date
      @dry_run = dry_run
      @via = via
      @client = client
    end

    private

    attr_reader :user, :date, :dry_run, :via, :client

    # @return [Meeting, nil] with its talks, songs and scheduler loaded
    def meeting
      return @meeting if defined?(@meeting)

      @meeting = user.unit.meetings.includes(:talks, :songs, :scheduler).find_by(date: date)
    end

    def missing_meeting
      refused("The ward has no meeting on #{date.iso8601}. Create the meeting first, with its meeting type.",
              code: :not_found)
    end

    # @return [Talk, nil] the meeting's talk at that position, from the loaded talks
    def talk_at(position)
      meeting.talks.find { it.position == position }
    end

    def missing_talk(position)
      count = meeting.talks.size
      refused("The meeting on #{date.iso8601} has no talk in position #{position}; it has " \
              "#{count} #{'talk'.pluralize(count)}.", code: :not_found)
    end

    # @param speaker [Object] the name the client believes is speaking in that position
    # @return [ApiWrite::Result, nil] a refusal, or nil when the talk's speaker is the one named
    def stale_view(talk, speaker)
      return refused("speaker must name the talk's current speaker, so the right talk changes.") unless text?(speaker)
      return if same_name?(talk.speaker_name, speaker)

      refused("Position #{talk.position} is #{talk.speaker_name}'s talk, not #{speaker.squish}'s. Get the meeting " \
              "again to see its talks as they are now.",
              code: :conflict, details: { talk: ::TalkSerializer.call(talk) })
    end

    # How a speaker's name matches the unit's members, as Talk#match_member will link it on save: "one", "none" or
    # "several". Only the count, never the members themselves.
    def member_match(name)
      case user.unit.members.where(name: name).limit(2).count
      when 0 then "none"
      when 1 then "one"
      else "several"
      end
    end

    def same_name?(name, other)
      name.to_s.squish.casecmp?(other.to_s.squish)
    end

    def text?(value)
      value.is_a?(::String) && value.squish.present?
    end

    # @return [String, nil] a message when a topic or purpose given is neither text nor null
    def optional_text_error(**values)
      values.each do |name, value|
        return "#{name} must be text, or null to leave it empty." unless value.nil? || value.is_a?(::String)
      end
      nil
    end

    def answer(changes)
      ::ApiWrite::Result.answered(dry_run: dry_run, changes: changes, meeting: meeting)
    end

    def log(action, talk)
      ::ApiWrite.log(via: via, client: client, user: user, action: action, record: talk)
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
