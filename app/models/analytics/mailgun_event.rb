module Analytics
  class MailgunEvent < Analytics::EmailEvent
    # Mailgun's reasons are short codes such as "bounce" and "suppress-bounce". Anything else might be a server's reply.
    REASON_CODE = /\A[a-z]+(?:-[a-z]+)*\z/
    MAX_REASON_LENGTH = 40

    alias_attribute :mailgun_event_id, :provider_event_id
    alias_attribute :mailgun_message_id, :provider_message_id
    alias_attribute :recipient, :email

    def reason_code
      reason[REASON_CODE] if reason && reason.length <= MAX_REASON_LENGTH
    end
  end
end
