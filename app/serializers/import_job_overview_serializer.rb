# One membership import in the list_import_jobs MCP tool's answer to a site admin: its ward, status, counts and times.
# Never `logs` or `error_message`, which hold the names and details of the members in the paste, nor who ran it. See
# "Admin tools" in dev/api.md.
class ImportJobOverviewSerializer
  # @param import_job [ImportJob]
  # @return [Hash]
  def self.call(import_job)
    {
      unit_name: import_job.unit.name,
      kind: import_job.kind,
      status: import_job.status,
      row_count: import_job.row_count,
      succeeded_count: import_job.succeeded_count,
      failed_count: import_job.failed_count,
      ignored_count: import_job.ignored_count,
      created_at: import_job.created_at.iso8601,
      started_at: import_job.started_at&.iso8601,
      elapsed_seconds: import_job.elapsed_seconds,
    }
  end
end
