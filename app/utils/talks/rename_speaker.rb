module Talks
  # Changes one speaker name to another on every talk in the unit that gives it and links to no member, for the
  # rename_speaker MCP tool. Saving a talk links it to the member whose name is the new one (Talk#match_member), so
  # renaming "Bro. Smith" to "Smith, John" brings those talks into that member's speaking history. Talks already linked
  # to a member are left alone. The caller has already checked the write scope and TalkPolicy.
  class RenameSpeaker
    # @param user [User] the leader making the change
    # @param speaker [Object] the name as the talks give it now
    # @param new_speaker [Object] the name to give them instead
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, speaker:, new_speaker:, dry_run:, via:, client:)
      @user = user
      @speaker = speaker
      @new_speaker = new_speaker
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      return refused("speaker must be the name the talks give now.") unless text?(speaker)
      return refused("new_speaker must be the name to give the talks instead.") unless text?(new_speaker)

      talks = unlinked_talks
      return missing_talks if talks.empty?
      return refused("new_speaker is the name the talks already give.") if new_name == talks.first.speaker_name

      changes = talks.map { change(it) }
      commit(talks) unless dry_run
      answer(changes)
    end

    private

    attr_reader :user, :speaker, :new_speaker, :dry_run, :via, :client

    # @return [Array<Talk>] oldest meeting first, in program order
    def unlinked_talks
      user.unit.talks.where(member_id: nil, speaker_name: speaker.squish).includes(:meeting)
          .reorder(::Meeting.arel_table[:date].asc, ::Talk.arel_table[:position].asc).to_a
    end

    def new_name
      new_speaker.squish
    end

    def missing_talks
      refused("No talk in the ward that matches no member gives the speaker name #{speaker.squish}. " \
              "list_unmatched_speakers lists the names as the talks give them.", code: :not_found)
    end

    def change(talk)
      before = ::TalkSerializer.call(talk)
      talk.speaker_name = new_name
      ::ApiWrite.change("update", "talk", before: before, after: ::TalkSerializer.call(talk),
                                          date: talk.meeting.date.iso8601)
    end

    def commit(talks)
      ::Talk.transaction { talks.each(&:save!) }
      talks.each { ::ApiWrite.log(via: via, client: client, user: user, action: "update", record: it) }
    end

    # How the new name matches the unit's members, as Talk#match_member will link it on save: "one", "none" or
    # "several". Only the count, never the members themselves.
    def member_match
      case user.unit.members.where(name: new_name).limit(2).count
      when 0 then "none"
      when 1 then "one"
      else "several"
      end
    end

    def answer(changes)
      body = { dry_run: dry_run, speaker: speaker.squish, new_speaker: new_name, member_match: member_match,
               changes: changes }
      ::ApiWrite::Result.new(body: body, error: nil, code: nil, details: {})
    end

    def text?(value)
      value.is_a?(::String) && value.squish.present?
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
