# Deletes the pasted text of any import older than ImportJob::PASTED_TEXT_RETENTION that still has it. ImporterJob
# deletes the text as soon as an import ends, so this is for one that never ended, such as when the worker was stopped
# partway. Runs daily from config/recurring.yml.
class ImportTextSweepJob < ::ApplicationJob
  queue_as :default

  def perform(*_args)
    ::ImportJob.where(created_at: ...::ImportJob::PASTED_TEXT_RETENTION.ago).joins(:raw_data_attachment)
               .find_each(&:delete_pasted_text)
  end
end
