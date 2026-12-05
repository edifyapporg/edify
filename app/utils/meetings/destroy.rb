module Meetings
  # Deletes one of a leader's unit's meetings, for DELETE /api/v1/meetings/:date and the delete_meeting MCP tool. The
  # caller has already checked the write scope and MeetingPolicy#destroy?, and parsed the date.
  #
  # As in the web app, a meeting with talks can't be deleted: a talk takes its date and ward from its meeting, so the
  # talks are removed first. Its songs are deleted with it, and the answer lists each one. A repeat finds no meeting and
  # is not found, so it never deletes anything else.
  class Destroy
    # @param user [User] the leader deleting the meeting
    # @param date [Date]
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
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

    def call
      meeting = user.unit.meetings.includes(:songs, :scheduler).find_by(date: date)
      return missing_meeting unless meeting
      return talks_refusal(meeting) if meeting.talks.exists?

      changes = changes_for(meeting)
      unless dry_run
        songs = meeting.songs.to_a
        return refused(meeting.errors.full_messages.to_sentence) unless meeting.destroy

        log(meeting, songs)
      end
      ::ApiWrite::Result.answered(dry_run: dry_run, changes: changes, meeting: nil)
    end

    private

    attr_reader :user, :date, :dry_run, :via, :client

    def changes_for(meeting)
      [
        ::ApiWrite.change("destroy", "meeting", before: ::MeetingSerializer.attributes(meeting), after: nil),
        *meeting.songs.map do |song|
          ::ApiWrite.change("destroy", "song", before: ::SongSerializer.call(song), after: nil)
        end,
      ]
    end

    def log(meeting, songs)
      [meeting, *songs].each do |record|
        ::ApiWrite.log(via: via, client: client, user: user, action: "destroy", record: record)
      end
    end

    def missing_meeting
      refused("The ward has no meeting on #{date.iso8601}.", code: :not_found)
    end

    def talks_refusal(meeting)
      count = meeting.talks.count
      refused("The meeting on #{date.iso8601} has #{count} #{'talk'.pluralize(count)}, so it can't be deleted. " \
              "Remove its talks first, then delete the meeting.")
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
