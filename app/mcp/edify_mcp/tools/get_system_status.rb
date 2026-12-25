module EdifyMcp
  module Tools
    # Reports whether Edify itself is working, with SystemStatus. Only site admins see or can call it
    # (EdifyMcp::Server::ADMIN_TOOLS), and it checks SystemStatusPolicy too. It covers the whole site, so it returns
    # only what "Admin tools" in dev/api.md allows. It has no API endpoint.
    class GetSystemStatus < Tool
      tool_name "get_system_status"
      title "Get the system's status"
      description <<~DESC.squish
        For site admins: reports whether Edify itself is working, in counts, dates and statuses only. Times and days are
        UTC. recurring_jobs: each scheduled job, with last_run_at and last_run_status ("finished", "failed" or
        "unfinished"), both null if no run is on record, as for a job added since its last scheduled time. queue:
        failed_jobs counts the failed jobs still in the queue by job_class, latest first; overdue_count is the jobs due
        over an hour ago that haven't started, normally 0; and worker_last_seen_at is when a background worker last
        checked in, normally within the last few minutes. An old or null worker_last_seen_at means that no jobs are
        running and no emails are going out. notices: for each of the last 7 days, today first and so far incomplete,
        how many notices of each kind were created, one per person; empty counts means none that day. A notice is also
        emailed unless its recipient turned emails off, so these are not counts of emails. sign_ups_without_ward: the
        people who confirmed an account but have no ward and no request waiting, in total and among those who signed up
        in the last 30 days. failed_join_requests: the requests to join a ward in the last 30 days that Edify refused
        before they reached a bishopric, as the number of people who made them and the attempts for each reason:
        email_not_on_list (the person's email isn't on the ward's member list), ward_has_no_members (its members were
        never imported, so nobody can join) and ward_not_found (no ward has the name typed). Someone who then got in is
        still counted. The reason a job failed is not given, since it can hold member data: a site admin sees it
        in Mission Control on the Edify website. It needs a site admin.
      DESC
      input_schema(properties: {}, additionalProperties: false)
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:)
          log_call(server_context, {})
          return not_authorized unless authorized?(current_user(server_context), :system_status, :show?)

          respond_with(::SystemStatus.new.call)
        end
      end
    end
  end
end
