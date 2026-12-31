module EdifyMcp
  module Tools
    # Reports what happened to the email sent to one address, with EmailStatus, so a site admin can tell why someone
    # didn't get it. Only site admins see or can call it (EdifyMcp::Server::ADMIN_TOOLS), and it checks
    # EmailStatusPolicy too. It is the one tool that looks up a user's account: "Admin tools" in dev/api.md says why
    # it may, and what it returns. It has no API endpoint.
    class GetEmailStatus < Tool
      tool_name "get_email_status"
      title "Check why someone didn't get an email"
      description <<~DESC.squish
        For site admins: reports what happened to the email Edify sent to one address, such as a sign-up confirmation
        that someone says never came. Use only an address the admin gives you. Times are UTC. account is null if no
        account uses the address; check it for a typing mistake. Otherwise it has created_at, status, confirmed_at,
        confirmation_sent_at (when the last confirmation email to this address was sent, or null if none is on record)
        and notice_emails_on: false if the person turned off emailed notices in Edify's settings, which explains a
        missing notice, but never a missing confirmation, password reset, welcome or security email, since those are
        sent anyway.
        status is "confirmed", "unconfirmed" (signed up but hasn't confirmed, so can't sign in) or "pending_change"
        (someone with an account is changing to this address and hasn't confirmed it). events are the mail provider's
        reports for the address, newest first, each with time, event (such as "accepted", "delivered" or "failed"),
        status_code (the mail server's code) and reason (a short code such as "bounce"); either can be null. A
        status_code starting with 4 is usually a temporary failure that is tried again, and one starting with 5 a
        permanent one. total counts all the events; when it is more than limit, older ones are left out. Edify doesn't
        record which email an event is about, so match events to confirmation_sent_at by time, and say that the match is
        an estimate. A delivered email that the person can't find is probably in a spam folder. No events means no
        report arrived, not that no email was sent. This tool only looks and can't send anything. It needs a site
        admin.
      DESC
      input_schema(
        properties: {
          email: {
            type: "string", minLength: 3, maxLength: 254, pattern: "@",
            description: "The whole email address to check. Capital letters don't matter."
          },
          limit: {
            type: "integer", minimum: 1, maximum: ::EmailStatus::MAX_LIMIT,
            description: "Most events to return. Default #{::EmailStatus::DEFAULT_LIMIT}."
          },
        },
        required: ["email"],
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(email:, server_context:, limit: ::EmailStatus::DEFAULT_LIMIT)
          # The address is left out of the log.
          log_call(server_context, { limit: limit })
          return not_authorized unless authorized?(current_user(server_context), :email_status, :show?)

          respond_with(::EmailStatus.new(email, limit: limit).call)
        end
      end
    end
  end
end
