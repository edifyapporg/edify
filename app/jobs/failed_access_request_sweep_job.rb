# Deletes failed requests to join a ward older than FailedAccessRequest::RETENTION. Runs daily, from
# config/recurring.yml.
class FailedAccessRequestSweepJob < ::ApplicationJob
  queue_as :default

  def perform(*_args)
    ::FailedAccessRequest.where(created_at: ...::FailedAccessRequest::RETENTION.ago).in_batches(&:delete_all)
  end
end
