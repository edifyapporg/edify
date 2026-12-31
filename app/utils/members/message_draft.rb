module Members
  # Edify's wording for a message to one member about speaking (SpeakerMessage), for the draft_speaker_message MCP tool.
  # Nothing is sent or saved. The caller has already checked SpeakerPolicy#message?.
  #
  # The wording is about the member's next talk, or the one on the date given. Only an invitation can be drafted before
  # a talk is planned. The answer never holds contact details, and the wording is written as if the member had no
  # parents on record, since naming them would tell a connected app who is in a household (dev/api.md).
  class MessageDraft
    # @param user [User] the leader the message is from
    # @param member [String] the member's name, as search_members gives it
    # @param template [Symbol] one of SpeakerMessage::TEMPLATES
    # @param date [Date, nil] the meeting's date, or nil for the member's next talk
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, member:, template:, date: nil)
      @user = user
      @member_name = member.squish
      @template = template
      @date = date
    end

    def call
      return refused("date must be today or later.") if date&.past?

      members = user.unit.visible_members_for(user).named(member_name).limit(2).to_a
      return refused(member_error(members)) unless members.one?

      member = members.first
      talk = next_talk(member)
      return refused(no_talk_error(member)) if talk.nil? && template != :invitation

      ::ApiWrite::Result.new(body: draft(member, talk), error: nil, code: nil, details: {})
    end

    private

    attr_reader :user, :member_name, :template, :date

    def next_talk(member)
      talks = member.talks.joins(:meeting).includes(:meeting)
      talks = talks.where(meetings: { date: date || (::Date.current..) })
      talks.reorder(::Meeting.arel_table[:date].asc, *::Talk.program_order).first
    end

    def draft(member, talk)
      message = message_for(member, talk)
      {
        member: member.name,
        message: template.to_s,
        date: talk ? talk.date : date,
        talk: talk && { purpose: talk.purpose, topic: talk.topic },
        paused_until: member.paused? ? member.paused_until : nil,
        text: message.sms_body,
        email: { subject: message.subject, body: message.email_body },
      }
    end

    def message_for(member, talk)
      ::SpeakerMessage.new(template: template, member: member, meeting_date: talk ? talk.date : date,
                           purpose: talk&.purpose, topic: talk&.topic, speaker_name: member.name, sender: user,
                           unit: user.unit, include_parents: false)
    end

    def member_error(members)
      if members.empty?
        "No member of the ward is named #{member_name}. Use search_members to see how the name is recorded."
      else
        "More than one member is named #{member_name}, so a name can't choose between them. The leader can write " \
          "to the right one from the Members page in Edify."
      end
    end

    def no_talk_error(member)
      planned = date ? "a talk planned on #{date.iso8601}" : "an upcoming talk"
      "#{member.name} doesn't have #{planned}, so only an invitation can be drafted."
    end

    def refused(message)
      ::ApiWrite::Result.refused(message)
    end
  end
end
