# Whether Edify itself is working, for the get_system_status MCP tool: the recurring jobs' last runs, the job queue, the
# notices sent this week, the people who signed up but have no ward, and the failed requests to join one. It gives
# counts, dates and statuses only, never a person's name or a failed job's error or arguments, which can hold member
# data.
class SystemStatus
  # A job waiting longer than this past its time is overdue: a working queue starts one within seconds.
  OVERDUE_AFTER = 1.hour
  NOTICE_DAYS = 7
  RECENT_SIGN_UP_DAYS = 30
  FAILED_JOIN_REQUEST_DAYS = 30

  # @return [Hash]
  def call
    {
      recurring_jobs: recurring_jobs,
      queue: queue,
      notices: notices,
      sign_ups_without_ward: sign_ups_without_ward,
      failed_join_requests: failed_join_requests,
    }
  end

  private

  def recurring_jobs
    last_runs = latest_executions.index_by(&:task_key)
    ::SolidQueue::RecurringTask.order(:key).map do |task|
      last_run = last_runs[task.key]
      {
        name: task.key,
        job_class: task.class_name,
        schedule: task.schedule,
        last_run_at: last_run&.run_at&.iso8601,
        last_run_status: (run_status(last_run.job) if last_run),
      }
    end
  end

  # The latest run of each recurring job, in one query however many runs are kept.
  def latest_executions
    ::SolidQueue::RecurringExecution.select("DISTINCT ON (task_key) *").order(:task_key, run_at: :desc)
                                    .includes(job: :failed_execution)
  end

  def run_status(job)
    return "finished" if job.finished_at

    job.failed_execution ? "failed" : "unfinished"
  end

  def queue
    {
      failed_jobs: failed_jobs,
      overdue_count: overdue_jobs.count,
      worker_last_seen_at: ::SolidQueue::Process.where(kind: "Worker").maximum(:last_heartbeat_at)&.iso8601,
    }
  end

  # The failed jobs still in the queue, by class, with the latest failure first.
  def failed_jobs
    ::SolidQueue::FailedExecution.joins(:job).group("solid_queue_jobs.class_name")
                                 .pluck("solid_queue_jobs.class_name", ::Arel.star.count,
                                        ::SolidQueue::FailedExecution.arel_table[:created_at].maximum)
                                 .sort_by(&:last).reverse
                                 .map do |job_class, count, last_failed_at|
      { job_class: job_class, count: count, last_failed_at: last_failed_at.iso8601 }
    end
  end

  # Jobs due a while ago that no worker has started.
  def overdue_jobs
    ::SolidQueue::Job.where(finished_at: nil, scheduled_at: ...OVERDUE_AFTER.ago)
                     .where.missing(:failed_execution, :claimed_execution)
  end

  # Each of the last days, today first, with how many notices of each kind were created. A day without any is still
  # listed, so that "none were sent" can't be mistaken for missing data.
  def notices
    days = (0...NOTICE_DAYS).map { ::Date.current - it }
    counts = ::Noticed::Notification.where(created_at: days.last.beginning_of_day..)
                                    .group("DATE(created_at)", :type).count
    days.map do |day|
      on_day = counts.select { |(date, _), _| date == day }
      { date: day.iso8601, counts: on_day.to_h { |(_, type), count| [type.delete_suffix("::Notification"), count] } }
    end
  end

  # Confirmed users who stopped before setting up a ward or asking to join one, or whose request was rejected.
  def sign_ups_without_ward
    users = ::User.where.not(confirmed_at: nil).where(unit_id: nil, admin: [false, nil])
                  .where.not(id: ::AccessRequest.pending.select(:user_id))
    { total: users.count, last_30_days: users.where(created_at: RECENT_SIGN_UP_DAYS.days.ago..).count }
  end

  # The last 30 days' requests to join a ward that couldn't be made: how many people made them, and how many there were
  # for each reason, listing the reasons without any.
  def failed_join_requests
    recent = ::FailedAccessRequest.where(created_at: FAILED_JOIN_REQUEST_DAYS.days.ago..)
    counts = recent.group(:reason).count
    {
      people: recent.distinct.count(:user_id),
      attempts: ::FailedAccessRequest.reasons.keys.to_h { [it.to_sym, counts.fetch(it, 0)] },
    }
  end
end
