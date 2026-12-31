# Deletes history of changes (PaperTrail's versions) older than RETENTION, which the Privacy Policy states. Runs daily,
# from config/recurring.yml.
class HistorySweepJob < ::ApplicationJob
  RETENTION = 3.years

  queue_as :default

  def perform(*_args)
    ::PaperTrail::Version.where(created_at: ...RETENTION.ago).in_batches(&:delete_all)
  end
end
