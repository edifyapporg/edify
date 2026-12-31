require "rails_helper"

RSpec.describe Analytics::MailgunEvent do
  it "inherits from Analytics::EmailEvent" do
    expect(described_class.superclass).to eq(Analytics::EmailEvent)
  end

  it "aliases mailgun_event_id to provider_event_id" do
    event = described_class.new(mailgun_event_id: "abc123")
    expect(event.provider_event_id).to eq("abc123")
  end

  it "aliases mailgun_message_id to provider_message_id" do
    event = described_class.new(mailgun_message_id: "msg456")
    expect(event.provider_message_id).to eq("msg456")
  end

  it "aliases recipient to email" do
    event = described_class.new(recipient: "user@example.com")
    expect(event.email).to eq("user@example.com")
  end

  it "gives a reason that is a short code and nothing else" do
    reasons = ["bounce", "suppress-bounce", "No mailbox for a@b.com", "a" * 41, "", nil]
    codes = reasons.map { described_class.new(reason: it).reason_code }
    expect(codes).to eq(["bounce", "suppress-bounce", nil, nil, nil, nil])
  end

  it "persists with the correct STI type" do
    event = described_class.create!(email: "a@b.com", event: "delivered", timestamp: Time.current)
    expect(event.reload.type).to eq("Analytics::MailgunEvent")
  end
end
