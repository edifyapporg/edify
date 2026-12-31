require "rails_helper"

RSpec.describe SystemStatus do
  subject(:status) { described_class.new.call }

  let(:now) { Time.zone.local(2026, 12, 25, 15, 30) }

  before { travel_to(now) }

  def create_job(class_name, **attributes)
    SolidQueue::Job.create!(class_name: class_name, queue_name: "default", **attributes)
  end

  def fail_job(class_name, at:, message: "Zz, Member failed")
    create_job(class_name, arguments: { "arguments" => ["Zz, Member"] }).tap do |job|
      job.failed_with(RuntimeError.new(message))
      job.failed_execution.update!(created_at: at)
    end
  end

  it "gives exactly these parts" do
    expect(status.keys).to eq(%i[recurring_jobs queue notices email sign_ups_without_ward failed_join_requests])
  end

  describe "recurring_jobs" do
    before do
      { "a_finished" => "OauthSweepJob", "b_failed" => "SetupReminderJob", "c_running" => "MeetingScheduleNotifyJob",
        "d_new" => "OauthSweepJob" }.each do |key, class_name|
        SolidQueue::RecurringTask.create!(key: key, class_name: class_name, schedule: "at 3pm every day")
      end
    end

    def run(key, job, at:)
      SolidQueue::RecurringExecution.create!(job: job, task_key: key, run_at: at)
    end

    it "gives each job's latest run and how it went" do
      run("a_finished", fail_job("OauthSweepJob", at: 1.day.ago), at: 1.day.ago)
      run("a_finished", create_job("OauthSweepJob", finished_at: 29.minutes.ago), at: 30.minutes.ago)
      run("b_failed", fail_job("SetupReminderJob", at: 30.minutes.ago), at: 30.minutes.ago)
      run("c_running", create_job("MeetingScheduleNotifyJob"), at: 30.minutes.ago)

      expect(status[:recurring_jobs]).to eq(
        [
          ["a_finished", "OauthSweepJob", "2026-12-25T15:00:00Z", "finished"],
          ["b_failed", "SetupReminderJob", "2026-12-25T15:00:00Z", "failed"],
          ["c_running", "MeetingScheduleNotifyJob", "2026-12-25T15:00:00Z", "unfinished"],
          ["d_new", "OauthSweepJob", nil, nil],
        ].map do |name, job_class, last_run_at, last_run_status|
          { name: name, job_class: job_class, schedule: "at 3pm every day", last_run_at: last_run_at,
            last_run_status: last_run_status }
        end
      )
    end
  end

  describe "queue" do
    it "counts failed jobs by class, latest first, without their errors or arguments" do
      fail_job("ImporterJob", at: 3.days.ago)
      fail_job("ImporterJob", at: 2.days.ago)
      fail_job("Noticed::EventJob", at: 1.day.ago)

      expect(status.dig(:queue, :failed_jobs)).to eq(
        [
          { job_class: "Noticed::EventJob", count: 1, last_failed_at: "2026-12-24T15:30:00Z" },
          { job_class: "ImporterJob", count: 2, last_failed_at: "2026-12-23T15:30:00Z" },
        ]
      )
      expect(status.to_json).not_to include("Zz, Member")
    end

    it "counts only jobs due over an hour ago that haven't started or failed" do
      create_job("OauthSweepJob", scheduled_at: 2.hours.ago)
      create_job("OauthSweepJob", scheduled_at: 30.minutes.ago)
      create_job("OauthSweepJob", scheduled_at: 1.day.from_now)
      create_job("OauthSweepJob", scheduled_at: 2.hours.ago, finished_at: 1.hour.ago)
      create_job("OauthSweepJob", scheduled_at: 2.hours.ago).failed_with(RuntimeError.new("Stopped"))
      started = create_job("OauthSweepJob", scheduled_at: 2.hours.ago)
      SolidQueue::ClaimedExecution.insert!({ job_id: started.id, created_at: now })

      expect(status.dig(:queue, :overdue_count)).to eq(1)
    end

    it "says when a worker last checked in, whatever the queue's other processes did" do
      expect(status.dig(:queue, :worker_last_seen_at)).to be_nil

      { "Worker" => 5.minutes.ago, "Dispatcher" => 1.minute.ago }.each do |kind, seen_at|
        SolidQueue::Process.create!(kind: kind, name: kind, pid: 1, last_heartbeat_at: seen_at)
      end
      expect(described_class.new.call.dig(:queue, :worker_last_seen_at)).to eq("2026-12-25T15:25:00Z")
    end
  end

  describe "notices" do
    before { Noticed::Notification.delete_all }

    # Noticed saves its notifications with the database's clock, which travel_to doesn't change.
    def notify(*recipients, at:)
      event = MissingMeetingsNotification.with(dates: [Date.new(2026, 12, 27)]).deliver(recipients)
      Noticed::Notification.where(event_id: event.id).update_all(created_at: at)
    end

    it "counts each day's by kind and recipient, listing days without any" do
      notify(users(:sunny_bishopric), users(:pleasant_one), at: 1.day.ago)
      notify(users(:sunny_bishopric), at: Time.zone.local(2026, 12, 19, 0, 0))
      notify(users(:sunny_bishopric), at: Time.zone.local(2026, 12, 18, 23, 59))

      expect(status[:notices]).to eq(
        [
          { date: "2026-12-25", counts: {} },
          { date: "2026-12-24", counts: { "MissingMeetingsNotification" => 2 } },
          { date: "2026-12-23", counts: {} },
          { date: "2026-12-22", counts: {} },
          { date: "2026-12-21", counts: {} },
          { date: "2026-12-20", counts: {} },
          { date: "2026-12-19", counts: { "MissingMeetingsNotification" => 1 } },
        ]
      )
    end
  end

  describe "email" do
    let(:address) { "zz.person@example.com" }

    def report(event, at:, **attributes)
      Analytics::MailgunEvent.create!(email: address, event: event, timestamp: at, **attributes)
    end

    it "lists every day when there are no events" do
      expect(status[:email]).to include(last_event_at: nil, failures: [])
      expect(status.dig(:email, :daily_events))
        .to eq((19..25).map { { date: "2026-12-#{it}", counts: {} } }.reverse)
    end

    it "counts each day's events by kind, for the last 7 days" do
      2.times { report("delivered", at: 1.day.ago) }
      report("complained", at: 1.day.ago)
      report("delivered", at: Time.zone.local(2026, 12, 19, 0, 0))
      report("delivered", at: Time.zone.local(2026, 12, 18, 23, 59))

      counts = status.dig(:email, :daily_events).to_h { it.values_at(:date, :counts) }
      expect(counts.compact_blank).to eq("2026-12-24" => { "delivered" => 2, "complained" => 1 },
                                         "2026-12-19" => { "delivered" => 1 })
    end

    it "gives the last event's time, however long ago" do
      report("delivered", at: 40.days.ago)
      report("delivered", at: 30.days.ago)

      expect(status.dig(:email, :last_event_at)).to eq("2026-11-25T15:30:00Z")
    end

    it "groups the last 7 days' failures by code and reason, most common first" do
      report("failed", at: 1.hour.ago, status: "421", reason: "generic")
      report("failed", at: 3.days.ago, status: "550", reason: "bounce")
      report("failed", at: 2.days.ago, status: "550", reason: "bounce")
      report("failed", at: 8.days.ago, status: "550", reason: "bounce")
      report("delivered", at: 1.hour.ago, status: "250")

      expect(status.dig(:email, :failures)).to eq(
        [
          { status_code: "550", reason: "bounce", count: 2, last_failed_at: "2026-12-23T15:30:00Z" },
          { status_code: "421", reason: "generic", count: 1, last_failed_at: "2026-12-25T14:30:00Z" },
        ]
      )
    end

    it "leaves out addresses, IP addresses and the mail server's replies" do
      report("failed", at: 1.hour.ago, status: "550 #{address}", reason: "No mailbox for #{address}",
                       response: "No mailbox for #{address}", ip: "203.0.113.7")

      expect(status.dig(:email, :failures)).to contain_exactly(include(status_code: nil, reason: nil, count: 1))
      expect(status.to_json).not_to include(address)
      expect(status.to_json).not_to include("203.0.113.7")
    end
  end

  describe "sign_ups_without_ward" do
    before { User.where(unit_id: nil).find_each { it.update!(unit: units(:sunny_hills)) } }

    def sign_up(created_at: 1.day.ago, confirmed_at: created_at, **attributes)
      User.create!(first_name: "New", last_name: "User", email: "#{SecureRandom.hex(4)}@example.com",
                   password: SecureRandom.hex, created_at: created_at, confirmed_at: confirmed_at, **attributes)
    end

    it "counts confirmed users with no ward, in all and in the last 30 days" do
      sign_up
      sign_up(created_at: 31.days.ago)

      expect(status[:sign_ups_without_ward]).to eq(total: 2, last_30_days: 1)
    end

    it "leaves out the unconfirmed, site admins and those whose request is pending, but not those rejected" do
      sign_up(confirmed_at: nil)
      sign_up(admin: true)
      AccessRequest.create!(user: sign_up, unit: units(:sunny_hills))
      AccessRequest.create!(user: sign_up, unit: units(:sunny_hills), rejected_at: now)

      expect(status[:sign_ups_without_ward]).to eq(total: 1, last_30_days: 1)
    end
  end

  describe "failed_join_requests" do
    def fail_request(user, reason, at: 1.day.ago)
      FailedAccessRequest.create!(user: users(user), unit: units(:sunny_hills), reason: reason, created_at: at)
    end

    it "lists every reason when there are none" do
      expect(status[:failed_join_requests]).to eq(
        people: 0, attempts: { email_not_on_list: 0, ward_has_no_members: 0, ward_not_found: 0 }
      )
    end

    it "counts the last 30 days' people and attempts, without names, emails or wards" do
      2.times { fail_request(:new_unit, :email_not_on_list) }
      fail_request(:new_unit, :ward_not_found)
      fail_request(:unassigned, :email_not_on_list)
      fail_request(:sunny_clerk, :ward_has_no_members, at: 31.days.ago)

      expect(status[:failed_join_requests]).to eq(
        people: 2, attempts: { email_not_on_list: 3, ward_has_no_members: 0, ward_not_found: 1 }
      )
    end
  end
end
