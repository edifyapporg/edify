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
      reorder(talk)
      commit(talk) unless dry_run
      answer([::ApiWrite.change("update", "talk", before: before, after: ::TalkSerializer.call(talk))])
    end

    private

    attr_reader :position, :speaker, :new_position

    def new_position_error
      count = meeting.talks.size
      return if new_position.is_a?(::Integer) && new_position.between?(1, count)

      refused("new_position must be a whole number from 1 to #{count}, the number of talks in the meeting.")
    end

    # Puts the loaded talks in their new order and numbers them from 1, in memory only, so a preview shows the meeting
    # as it would be.
    def reorder(talk)
      talks = meeting.talks.target
      talks.delete(talk)
      talks.insert(new_position - 1, talk)
      talks.each.with_index(1) { |each_talk, place| each_talk.position = place }
    end

    # Saves the new positions in one transaction. A database built from db/schema.rb checks the unique meeting and
    # position index on every row, not at commit as the migration's deferred constraint does, so the talks first step
    # aside to negative positions; acts_as_list's insert_at would collide there. Saving the moved talk last refreshes
    # open meeting pages, as a change in the web app does.
    def commit(talk)
      ::Talk.transaction do
        # Only the talks loaded here, so one added meanwhile, at the end, keeps its place.
        ::Talk.where(id: meeting.talks.map(&:id)).update_all("position = -position")
        meeting.talks.each { it.update_column(:position, it.position) }
        talk.touch
      end
      log("update", talk)
    end
  end
end
