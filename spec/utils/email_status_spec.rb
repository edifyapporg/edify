require "rails_helper"

RSpec.describe EmailStatus do
  subject(:status) { described_class.new(email).call }

  let(:email) { "zz.person@example.com" }
  let(:now) { Time.zone.local(2026, 12, 25, 15, 30) }
  let(:user) { users(:sunny_clerk) }

  before { travel_to(now) }

  def add_event(event = "delivered", type: Analytics::MailgunEvent, at: now, **attributes)
    type.create!(email: email, event: event, timestamp: at, **attributes)
  end

  it "has no account and no events for an unknown address" do
    expect(status).to eq(account: nil, limit: 20, total: 0, events: [])
  end

  describe "account" do
    it "describes a confirmed account, whatever the address's case and spaces" do
      user.update_columns(email: email, created_at: 2.days.ago, confirmed_at: 1.day.ago, confirmation_sent_at: 2.days.ago)

      expect(described_class.new(" ZZ.Person@Example.com ").call[:account]).to eq(
        created_at: "2026-12-23T15:30:00Z", status: "confirmed", confirmed_at: "2026-12-24T15:30:00Z",
        confirmation_sent_at: "2026-12-23T15:30:00Z", notice_emails_on: true
      )
    end

    it "describes an account that was never confirmed" do
      user.update_columns(email: email, confirmed_at: nil, confirmation_sent_at: 1.hour.ago)

      expect(status[:account]).to include(status: "unconfirmed", confirmed_at: nil,
                                          confirmation_sent_at: "2026-12-25T14:30:00Z")
    end

    it "says when the user has turned off emailed notices" do
      user.update_columns(email: email, notification_preference_email: false)
      expect(status[:account]).to include(notice_emails_on: false)
    end

    it "finds an address that an account is changing to" do
      user.update_columns(unconfirmed_email: email, confirmation_sent_at: 1.hour.ago)

      expect(status[:account]).to include(status: "pending_change", confirmed_at: nil,
                                          confirmation_sent_at: "2026-12-25T14:30:00Z")
    end

    it "doesn't count a confirmation email that went to the address the account is changing to" do
      user.update_columns(email: email, unconfirmed_email: "zz.new@example.com", confirmation_sent_at: 1.hour.ago)

      expect(status[:account]).to include(status: "confirmed", confirmation_sent_at: nil)
    end
  end

  describe "events" do
    it "gives the address's events, newest first, up to the limit" do
      add_event("accepted", at: 2.minutes.ago)
      add_event("failed", at: 1.minute.ago, status: "550", reason: "suppress-bounce")
      add_event("opened", at: 3.minutes.ago)
      Analytics::MailgunEvent.create!(email: "zz.other@example.com", event: "delivered", timestamp: now)

      answer = described_class.new(email, limit: 2).call
      expect(answer).to include(limit: 2, total: 3)
      expect(answer[:events]).to eq(
        [
          { time: "2026-12-25T15:29:00Z", event: "failed", status_code: "550", reason: "suppress-bounce" },
          { time: "2026-12-25T15:28:00Z", event: "accepted", status_code: nil, reason: nil },
        ]
      )
    end

    it "matches an event's address in any case" do
      Analytics::MailgunEvent.create!(email: "ZZ.Person@example.com", event: "delivered", timestamp: now)
      expect(status[:total]).to eq(1)
    end

    it "leaves out anything that could be the mail server's reply" do
      add_event("failed", status: "550 #{email}", reason: "550 no mailbox for #{email}", response: "No #{email} here")
      add_event("bounce", type: Analytics::SendgridEvent, status: "5.1.1", reason: "unknown", response: email)

      expect(status[:events].map { it.slice(:status_code, :reason) }).to contain_exactly(
        { status_code: nil, reason: nil }, { status_code: "5.1.1", reason: nil }
      )
    end
  end

  it "never gives an address, a name or a ward" do
    user.update_columns(email: email)
    add_event("failed", status: "550", reason: "bounce", response: "No mailbox for #{email}")

    expect(status[:account].keys).to eq(%i[created_at status confirmed_at confirmation_sent_at notice_emails_on])
    expect(status[:events].first.keys).to eq(%i[time event status_code reason])
    [email, user.first_name, user.unit.name].each { expect(status.to_json).not_to include(it) }
  end
end
