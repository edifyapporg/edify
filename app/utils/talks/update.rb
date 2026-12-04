module Talks
  # Changes the speaker, topic or purpose of the talk in one position, once its current speaker is confirmed. Only the
  # fields given change; a topic or purpose of nil empties it. A request that would change nothing succeeds with no
  # changes.
  class Update < Write
    # Marks a field the request left out, as distinct from one set to nil.
    KEEP = ::Object.new.freeze

    # @param position [Integer]
    # @param speaker [Object] the talk's current speaker, as the client believes
    # @param new_speaker [Object] the replacement speaker's name, or KEEP
    # @param topic [Object] text, nil, or KEEP
    # @param purpose [Object] text, nil, or KEEP
    def initialize(position:, speaker:, new_speaker: KEEP, topic: KEEP, purpose: KEEP, **)
      super(**)
      @position = position
      @speaker = speaker
      @changes = { speaker_name: new_speaker, topic: topic, purpose: purpose }.reject { |_, value| value.equal?(KEEP) }
    end

    def call
      return missing_meeting unless meeting

      talk = talk_at(position)
      return missing_talk(position) unless talk

      refusal = stale_view(talk, speaker) || invalid_changes
      return refusal if refusal

      before = ::TalkSerializer.call(talk)
      talk.assign_attributes(changes.merge(changes.slice(:speaker_name).transform_values(&:squish)))
      return refused(talk.errors.full_messages.to_sentence) unless talk.valid?
      return answer([]) unless talk.changed?

      change = change(before, talk)
      commit(talk) unless dry_run
      answer([change])
    end

    private

    attr_reader :position, :speaker, :changes

    def invalid_changes
      if changes.key?(:speaker_name) && !text?(changes[:speaker_name])
        return refused("new_speaker must be the new speaker's name.")
      end

      error = optional_text_error(**changes.slice(:topic, :purpose))
      refused(error) if error
    end

    def change(before, talk)
      details = talk.speaker_name_changed? ? { member_match: member_match(talk.speaker_name) } : {}
      ::ApiWrite.change("update", "talk", before: before, after: ::TalkSerializer.call(talk), **details)
    end

    def commit(talk)
      talk.save!
      log("update", talk)
    end
  end
end
