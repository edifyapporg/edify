module Talks
  # Moves the talk in one position to another place in its program, or to another of the unit's meetings, once its
  # current speaker is confirmed. Within a meeting the talks in between shift one place, as dragging a talk on the
  # meeting page does. Moving to another meeting closes the gap in the old program and makes room in the new one, in
  # one transaction, so a move is never half done. The answer's meeting is the one the talk ends up in, and each change
  # gives the talk's date before and after. Moving a talk to where it already is succeeds with no changes.
  class Move < Write
    # @param position [Integer]
    # @param speaker [Object] the talk's current speaker, as the client believes
    # @param new_position [Object, nil] where the talk should go; when moving to another meeting, nil for the end
    # @param new_date [Date, nil] the date of the meeting to move the talk to, or nil to keep it in its meeting
    def initialize(position:, speaker:, new_position: nil, new_date: nil, **)
      super(**)
      @position = position
      @speaker = speaker
      @new_position = new_position
      @new_date = new_date
    end

    def call
      return missing_meeting unless meeting

      talk = talk_at(position)
      return missing_talk(position) unless talk

      refusal = stale_view(talk, speaker) || destination_refusal(talk) || new_position_error
      return refusal if refusal
      return answer([]) if !moving_meetings? && target_position == position

      before = details(talk, meeting)
      dry_run ? preview(talk) : commit(talk)
      answer([::ApiWrite.change("update", "talk", before: before, after: details(talk, destination))])
    end

    private

    attr_reader :position, :speaker, :new_position, :new_date

    # @return [Meeting, nil] the meeting the talk moves to, with its talks, songs and scheduler loaded
    def destination
      return meeting if new_date.nil? || new_date == date
      return @destination if defined?(@destination)

      @destination = user.unit.meetings.includes(:talks, :songs, :scheduler).find_by(date: new_date)
    end

    def moving_meetings?
      !destination.equal?(meeting)
    end

    def destination_refusal(talk)
      return unless moving_meetings?
      unless destination
        return refused("The ward has no meeting on #{new_date.iso8601}. Create the meeting first, with its meeting " \
                       "type.", code: :not_found)
      end
      return refused(::Talk.new.errors.generate_message(:base, :general_conference)) if destination.general_conference?
      return unless destination.talks.any? { same_name?(it.speaker_name, talk.speaker_name) }

      refused("#{talk.speaker_name} already has a talk on #{new_date.iso8601}, so it isn't moved there.")
    end

    # The furthest place the talk can go: the end of its own program, or one past the end of another.
    def last_place
      moving_meetings? ? destination.talks.size + 1 : meeting.talks.size
    end

    def target_position
      new_position || last_place
    end

    def new_position_error
      if new_position.nil?
        return if moving_meetings?

        return refused("Give new_position, new_date or both.")
      end
      return if new_position.is_a?(::Integer) && new_position.between?(1, last_place)

      where = moving_meetings? ? "one past the talks on #{new_date.iso8601}" : "the number of talks in the meeting"
      refused("new_position must be a whole number from 1 to #{last_place}, #{where}.")
    end

    def details(talk, in_meeting)
      { date: in_meeting.date, **::TalkSerializer.call(talk) }
    end

    # Shows the meeting the talk ends up in as it would be, in memory only, numbering each program changed from 1.
    def preview(talk)
      meeting.talks.target.delete(talk)
      renumber(meeting.talks.target) if moving_meetings?
      destination.talks.target.insert(target_position - 1, talk)
      renumber(destination.talks.target)
    end

    def renumber(talks)
      talks.each.with_index(1) { |each_talk, place| each_talk.position = place }
    end

    # acts_as_list does the shifting, as when a talk is dragged on the meeting page. Changing the talk's meeting closes
    # the gap in the old program and puts the talk at the end of the new one; insert_at! then places it. Both saves are
    # in one transaction, so a move is never half done, and the bang forms raise rather than quietly not saving.
    # Saving refreshes open meeting pages. Reloading shows the new order.
    def commit(talk)
      ::Talk.transaction do
        talk.update!(meeting: destination) if moving_meetings?
        talk.insert_at!(target_position)
      end
      log("update", talk)
      destination.talks.reload
    end

    def answer(changes)
      ::ApiWrite::Result.answered(dry_run: dry_run, changes: changes, meeting: destination)
    end
  end
end
