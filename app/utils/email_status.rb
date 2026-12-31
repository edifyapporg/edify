# What happened to the email sent to one address, for the get_email_status MCP tool: the address's account, if any, and
# its latest delivery events. It answers about an address the caller already has, and never gives back an address, a
# name, a ward or the mail server's reply, which can quote the recipient. See "Admin tools" in dev/api.md.
class EmailStatus
  DEFAULT_LIMIT = 20
  MAX_LIMIT = 100
  # Mailgun's reasons are short codes such as "bounce" and "suppress-bounce". Anything else might be a server's reply.
  REASON_CODE = /\A[a-z]+(?:-[a-z]+)*\z/
  MAX_REASON_LENGTH = 40
  # An SMTP code such as 550, or an enhanced one such as 5.1.1.
  STATUS_CODE = /\A(?:\d{3}|\d\.\d{1,3}\.\d{1,3})\z/

  # @param email [String] in any case, with or without surrounding spaces
  # @param limit [Integer] the most events to give
  def initialize(email, limit: DEFAULT_LIMIT)
    @email = email.strip.downcase
    @limit = limit
  end

  # @return [Hash]
  def call
    { account: account, limit: limit, total: events.count, events: latest_events }
  end

  private

  attr_reader :email, :limit

  def account
    current = ::User.find_by(email: email)
    return current_account(current) if current

    # An address someone is changing to isn't in the email column until it's confirmed.
    changing = ::User.where(unconfirmed_email: email).order(confirmation_sent_at: :desc).first
    account_fields(changing, "pending_change", sent_at: changing.confirmation_sent_at) if changing
  end

  # While the user is changing to another address, the last confirmation email went there, not here.
  def current_account(user)
    account_fields(user, user.confirmed? ? "confirmed" : "unconfirmed",
                   confirmed_at: user.confirmed_at,
                   sent_at: (user.confirmation_sent_at if user.unconfirmed_email.blank?))
  end

  def account_fields(user, status, sent_at:, confirmed_at: nil)
    {
      created_at: user.created_at.iso8601,
      status: status,
      confirmed_at: confirmed_at&.iso8601,
      confirmation_sent_at: sent_at&.iso8601,
      notice_emails_on: user.notification_preference_email?,
    }
  end

  # Mail providers report the address as it was sent, which may not be in lower case.
  def events
    ::Analytics::EmailEvent.where("LOWER(email) = ?", email)
  end

  def latest_events
    events.order(timestamp: :desc, id: :desc).limit(limit).map do |event|
      {
        time: event.timestamp.iso8601,
        event: event.event,
        status_code: event.status&.slice(STATUS_CODE),
        reason: reason(event),
      }
    end
  end

  # SendGrid, which Edify used before Mailgun, gave the mail server's whole reply as its reason.
  def reason(event)
    return unless event.is_a?(::Analytics::MailgunEvent) && event.reason.to_s.length <= MAX_REASON_LENGTH

    event.reason&.slice(REASON_CODE)
  end
end
