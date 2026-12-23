# Remembers, in the session, which meetings the user changed since last seeing the meetings list, so the list can flash
# their rows on the way back (meetings/_meeting). The write actions record each meeting they change; the list takes
# them when it renders and forgets them.
module ChangedMeetings
  SESSION_KEY = :changed_meeting_ids
  # The most kept, so a long session of edits can't grow the session cookie without bound.
  MOST_KEPT = 20

  private

  # @param meetings [Array<Meeting>]
  def record_changed_meetings(*meetings)
    session[SESSION_KEY] = (Array(session[SESSION_KEY]) | meetings.map(&:id)).last(MOST_KEPT)
  end

  # @return [Array<Integer>] the meetings changed since the list last took them, which are then forgotten
  def take_changed_meeting_ids
    Array(session.delete(SESSION_KEY))
  end
end
