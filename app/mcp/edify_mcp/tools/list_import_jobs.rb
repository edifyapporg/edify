module EdifyMcp
  module Tools
    # Lists every ward's membership imports, newest first, so a site admin can see which failed or never finished. Only
    # site admins see or can call it (EdifyMcp::Server::ADMIN_TOOLS), and it checks ImportJobPolicy too. It reaches
    # across wards, so it returns only what "Admin tools" in dev/api.md allows. It has no API endpoint.
    class ListImportJobs < Tool
      DEFAULT_LIMIT = 50
      MAX_LIMIT = 200
      # The values of the outcome argument, each a scope on ImportJob.
      OUTCOMES = %w[failed unfinished].freeze

      tool_name "list_import_jobs"
      title "List membership imports"
      description <<~DESC.squish
        For site admins: lists the membership imports of every ward, not only the admin's own, newest first. Each
        gives unit_name (the ward), kind ("individuals" or "households", the tab of the Church's Member Directory that
        was pasted), status, row_count, succeeded_count, failed_count, ignored_count, created_at (when a leader
        submitted it), started_at (null if it hasn't started) and elapsed_seconds (null if it saved no rows). status
        is "waiting", "extracting", "transforming", "loading", "finished" or "failed". An import is "failed" when any
        row could not be saved, so compare succeeded_count with row_count: most of the ward may still have been
        imported. With nothing saved, the paste probably couldn't be read. An import normally finishes within
        minutes, so one still unfinished an hour after created_at has probably stopped. outcome "failed" or
        "unfinished" returns only those. A later import of the same ward and kind may have fixed an earlier failure,
        so check before calling a ward stuck. total is how many imports match; when it is more than limit, the oldest
        are left out. The reason for a failure is not given, since it can hold member data: a site admin sees it on
        the Edify website. It needs a site admin.
      DESC
      input_schema(
        properties: {
          outcome: {
            type: "string", enum: OUTCOMES,
            description: '"failed" for imports that failed, or "unfinished" for those waiting or still running. ' \
                         "Leave it out for all imports."
          },
          limit: {
            type: "integer", minimum: 1, maximum: MAX_LIMIT,
            description: "Most imports to return, newest first. Default #{DEFAULT_LIMIT}."
          },
        },
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, outcome: nil, limit: DEFAULT_LIMIT)
          log_call(server_context, { outcome: outcome, limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::ImportJob, :index_every_unit?)

          import_jobs = with_outcome(outcome)
          listed = import_jobs.most_recent_first.includes(:unit).limit(limit)
          respond_with(outcome: outcome, limit: limit, total: import_jobs.count,
                       import_jobs: listed.map { ::ImportJobOverviewSerializer.call(it) })
        end

        private

        # @param outcome [String, nil] one of OUTCOMES, or nil for every import
        # @return [ActiveRecord::Relation<ImportJob>]
        def with_outcome(outcome)
          case outcome
          when "failed" then ::ImportJob.failed
          when "unfinished" then ::ImportJob.unfinished
          else ::ImportJob.all
          end
        end
      end
    end
  end
end
