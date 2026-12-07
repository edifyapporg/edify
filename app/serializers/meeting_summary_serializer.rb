# A meeting in a list of meetings: its date, type, scheduler, speakers and songs, enough to see which meetings still
# need speakers or hymns. See MeetingSerializer for one meeting in full, and docs/api.md.
class MeetingSummarySerializer
  # @param meeting [Meeting] with talks, songs and scheduler loaded
  # @return [Hash]
  def self.call(meeting)
    {
      date: meeting.date,
      meeting_type: meeting.meeting_type,
      scheduler: meeting.scheduler&.name,
      speakers: meeting.talks.map(&:speaker_name),
      songs: ::Song.in_program_order(meeting.songs).map { |song| ::SongSerializer.call(song) },
    }
  end
end
