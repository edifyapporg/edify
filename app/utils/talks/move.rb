module Talks
  # Moves the talk in one position to another place in the program, once its current speaker is confirmed, as dragging
  # a talk on the meeting page does. The talks in between shift one place to make room, and the answer's meeting shows
  # the new order. Moving a talk to where it already is succeeds with no changes.
  class Move < Write
    # @param position [Integer]
    # @param speaker [Object] the talk's current speaker, as the client believes
    # @param new_position [Object] where the talk should go, from 1 to the number of talks
    def initialize(position:, speaker:, new_position:, **)
      super(**)
      @position = position
      @speaker = speaker
      @new_position = new_position
    end

    def call
      return missing_meeting unless meeting

      talk = talk_at(position)
      return missing_talk(position) unless talk

      refusal = stale_view(talk, speaker) || new_position_error
      return refusal if refusal
      return answer([]) if new_position == position

      before = ::TalkSerializer.call(talk)
      dry_run ? preview(talk) : commit(talk)
      answer([::ApiWrite.change("update", "talk", before: before, after: ::TalkSerializer.call(talk))])
    end

    private

    attr_reader :position, :speaker, :new_position

    def new_position_error
      count = meeting.talks.size
      return if new_position.is_a?(::Integer) && new_position.between?(1, count)

      refused("new_position must be a whole number from 1 to #{count}, the number of talks in the meeting.")
    end

    # Shows the meeting as it would be: the loaded talks in their new order, numbered from 1, in memory only.
    def preview(talk)
      talks = meeting.talks.target
      talks.delete(talk)
      talks.insert(new_position - 1, talk)
      talks.each.with_index(1) { |each_talk, place| each_talk.position = place }
    end

    # acts_as_list shifts the talks in between, as when a talk is dragged on the meeting page, and saving refreshes open
    # meeting pages. The positions pass through a duplicate on the way, which the deferred unique_meeting_id_position
    # constraint allows until the transaction commits. Reloading shows the new order.
    def commit(talk)
      ::Talk.transaction { talk.insert_at(new_position) }
      log("update", talk)
      meeting.talks.reload
    end
  end
end
