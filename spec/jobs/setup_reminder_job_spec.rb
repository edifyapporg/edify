require "rails_helper"

RSpec.describe SetupReminderJob, type: :job do
  subject(:perform_job) { described_class.new.perform }

  let(:leader) { users(:new_unit) }

  def create_ward(age:)
    Unit.create!(name: "Fountain Valley Ward", created_at: age.ago).tap do |unit|
      leader.update!(unit: unit, role: :bishopric)
    end
  end

  def reminders
    Noticed::Notification.where(type: "SetupReminderNotification::Notification")
  end

  def emails
    ActionMailer::Base.deliveries.select { it.subject.include?("import your members") }
  end

  it "reminds the bishopric of a ward three days old, and no one else" do
    unit = create_ward(age: 3.days)
    users(:unassigned).update!(unit: unit, role: :clerk)

    perform_job

    expect(reminders.map(&:recipient)).to eq([leader])
  end

  it "reminds a ward only once" do
    create_ward(age: 3.days)
    described_class.new.perform
    travel(1.day) { described_class.new.perform }

    expect(reminders.count).to eq(1)
  end

  it "still reminds a ward 13 days old, if a run was missed" do
    create_ward(age: 13.days)
    expect { perform_job }.to change(reminders, :count).by(1)
  end

  { "two days old" => 2.days, "more than 14 days old" => 15.days }.each do |description, age|
    it "does not remind a ward #{description}" do
      create_ward(age: age)
      expect { perform_job }.not_to change(reminders, :count)
    end
  end

  it "does not remind a ward that has imported members" do
    create_ward(age: 3.days).members.create!(name: "Doe, Jane", gender: :female, birth_year: 1980,
                                             synced_on: Date.current)
    expect { perform_job }.not_to change(reminders, :count)
  end

  it "reminds a ward with only members added by hand" do
    create_ward(age: 3.days).members.create!(name: "Doe, Jane", gender: :female, birth_year: 1980)
    expect { perform_job }.to change(reminders, :count).by(1)
  end

  it "waits for a ward to have someone in the bishopric" do
    create_ward(age: 3.days)
    leader.update!(role: :clerk)
    described_class.new.perform
    expect(reminders).to be_empty

    leader.update!(role: :bishopric)
    described_class.new.perform
    expect(reminders.count).to eq(1)
  end

  it "emails the leader, with links to the import page and the help page" do
    create_ward(age: 3.days)
    perform_enqueued_jobs { perform_job }

    expect(emails.map(&:to)).to eq([[leader.email]])
    [emails.first.html_part, emails.first.text_part].each do |part|
      expect(part.decoded).to include("Fountain Valley Ward", "/import_jobs/new", "support@edifyapp.org",
                                      "https://docs.edifyapp.org/getting-started/importing-members/")
    end
  end

  it "only shows the notice under the bell to a leader who turned off emails" do
    create_ward(age: 3.days)
    leader.update!(notification_preference_email: false)
    perform_enqueued_jobs { perform_job }

    expect(reminders.count).to eq(1)
    expect(emails).to be_empty
  end
end
