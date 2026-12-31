module EdifyMcp
  module Tools
    # Edify's wording for an invitation, preparation guidance or reminder, with Members::MessageDraft. It sends nothing.
    # It has no API endpoint yet.
    class DraftSpeakerMessage < Tool
      TEMPLATES = ::SpeakerMessage::TEMPLATES.map(&:to_s).freeze

      tool_name "draft_speaker_message"
      title "Draft a message to a speaker"
      description <<~DESC.squish
        Writes a message from the leader to one member about speaking in sacrament meeting, in Edify's standard wording
        for the member's age: an invitation to speak, preparation guidance after the member accepts, or a reminder
        before the meeting. It sends and saves nothing, and Edify can't send it: give the leader the draft to send. It
        returns the same message as a short text and as an email with its subject. The message is about the member's
        next planned talk, or the one on the date given, with its topic and purpose; talk is null when none is planned.
        Only an invitation can be drafted before a talk is planned, and without a date it asks when the member could
        speak. Use this wording rather than writing your own, and change it only as the leader asks. If paused_until
        isn't null, the member's speaking invitations are paused: tell the leader before offering an invitation. For a
        youth or child, remind the leader to include a parent; the draft doesn't name the parents, though the messages
        Edify's own website offers do. It needs a bishopric or clerk role.
      DESC
      input_schema(
        properties: {
          member: {
            type: "string", minLength: 1,
            description: "The member's name as search_members gives it, \"Last, First\"."
          },
          message: {
            type: "string", enum: TEMPLATES, default: "invitation",
            description: "Which message to write. Default invitation."
          },
          date: {
            type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$",
            description: "The meeting's date, as YYYY-MM-DD, today or later. Omit for the member's next planned talk."
          },
        },
        required: ["member"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(member:, server_context:, message: "invitation", date: nil)
          log_call(server_context, { member: member, message: message, date: date })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, :speaker, :message?)

          meeting_date = date && parse_date(date)
          return respond_with_error("#{date} is not a real date. Use YYYY-MM-DD.") if date && meeting_date.nil?

          result = ::Members::MessageDraft.call(user: user, member: member, template: message.to_sym,
                                                date: meeting_date)
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
