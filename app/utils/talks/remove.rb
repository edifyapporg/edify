module Talks
  # Removes the talk in one position, once its current speaker is confirmed. The talks after it move up one place, and
  # the answer's meeting shows the new order. Removing a talk that is already gone finds a different speaker or no talk
  # in that position, and is refused, so a repeated request never removes a second talk.
  class Remove < Write
    # @param position [Integer]
    # @param speaker [Object] the talk's current speaker, as the client believes
    def initialize(position:, speaker:, **)
      super(**)
      @position = position
      @speaker = speaker
    end

    def call
      return missing_meeting unless meeting

      talk = talk_at(position)
      return missing_talk(position) unless talk

      refusal = stale_view(talk, speaker)
      return refusal if refusal

      change = ::ApiWrite.change("destroy", "talk", before: ::TalkSerializer.call(talk), after: nil)
      dry_run ? preview_without(talk) : commit(talk)
      answer([change])
    end

    private

    attr_reader :position, :speaker

    # Shows the meeting as it would be: the talk gone and the later talks moved up, in memory only.
    def preview_without(talk)
      meeting.talks.target.delete(talk)
      meeting.talks.each { it.position -= 1 if it.position > talk.position }
    end

    # acts_as_list moves the later talks up in the database; reloading shows their new positions.
    def commit(talk)
      talk.destroy!
      log("destroy", talk)
      meeting.talks.reload
    end
  end
end
