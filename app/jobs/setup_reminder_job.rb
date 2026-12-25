# Once per ward, a few days after it's created, emails its bishopric if no import has saved any members.
class SetupReminderJob < ::ApplicationJob
  queue_as :default

  # How old a ward is when it's reminded. The oldest age leaves time to make up a missed daily run, without emailing
  # wards that were created long ago.
  YOUNGEST = 3.days
  OLDEST = 14.days

  def perform(*_args)
    ::Unit.where(created_at: OLDEST.ago..YOUNGEST.ago).find_each { remind(it) }
  end

  private

  def remind(unit)
    return if ::Units::SetupChecklist.new(unit: unit).members_imported?
    return if ::SetupReminderNotification.exists?(record: unit)

    # With no one to remind, nothing is saved, so someone given the role in the next few days still gets it.
    recipients = unit.users.bishopric.to_a
    ::SetupReminderNotification.with(record: unit, unit: unit).deliver(recipients) if recipients.any?
  end
end
