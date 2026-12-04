module Talks
  # Adds a talk at the end of a meeting's program. Adding a speaker already on the meeting changes nothing, so a
  # repeated request is harmless.
  class Add < Write
    # @param speaker [Object] the speaker's name
    # @param topic [Object] text or nil
    # @param purpose [Object] text or nil
    def initialize(speaker:, topic: nil, purpose: nil, **)
      super(**)
      @speaker = speaker
      @topic = topic
      @purpose = purpose
    end

    def call
      return missing_meeting unless meeting
      return refused("speaker must be the speaker's name.") unless text?(speaker)

      error = optional_text_error(topic: topic, purpose: purpose)
      return refused(error) if error
      return answer([]) if meeting.talks.any? { same_name?(it.speaker_name, speaker) }

      talk = meeting.talks.build(speaker_name: speaker.squish, topic: topic, purpose: purpose,
                                 position: meeting.talks.filter_map(&:position).max.to_i + 1)
      return refused(talk.errors.full_messages.to_sentence) unless talk.valid?

      commit(talk) unless dry_run
      answer([::ApiWrite.change("create", "talk", before: nil, after: ::TalkSerializer.call(talk),
                                                  member_match: member_match(talk.speaker_name))])
    end

    private

    attr_reader :speaker, :topic, :purpose

    def commit(talk)
      talk.save!
      log("create", talk)
    end
  end
end
