# One meeting in full: what every role already sees on the meetings page (its type, its scheduler and the people
# taking part by name, its talks and its songs). Never member ids, user records, contact details or notes. The
# scheduler is the one user field the API returns, and only as the leader's name. See docs/api.md.
class MeetingSerializer
  # @param meeting [Meeting]
  # @return [Hash]
  def self.call(meeting)
    attributes(meeting).merge(
      contributors: contributors(meeting),
      talks: meeting.talks.map { |talk| ::TalkSerializer.call(talk) },
      # Meeting#songs is already in program order, except for songs a write's preview has built but not saved.
      songs: ::Song.in_program_order(meeting.songs).map { |song| ::SongSerializer.call(song) }
    )
  end

  # The meeting's own fields, without its program: what a write's changes show for a meeting record.
  # @param meeting [Meeting]
  # @return [Hash]
  def self.attributes(meeting)
    { date: meeting.date, meeting_type: meeting.meeting_type, scheduler: meeting.scheduler&.name }
  end

  # @return [Hash] presider, conductor, chorister, organist, opening_prayer and closing_prayer, each a name or nil
  def self.contributors(meeting)
    ::Meeting::CONTRIBUTOR_TITLES.keys.to_h do |attribute|
      [attribute.to_s.delete_suffix("_name").to_sym, meeting.public_send(attribute)]
    end
  end
  private_class_method :contributors
end
