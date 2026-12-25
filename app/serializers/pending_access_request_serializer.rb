# One request in the list_access_requests MCP tool's answer to a site admin: the ward, who asked and since when. Never
# the requester's email address or phone number. See "Admin tools" in dev/api.md.
class PendingAccessRequestSerializer
  # @param row [AccessRequests::Pending::Row]
  # @return [Hash]
  def self.call(row)
    {
      unit_name: row.unit_name,
      requester_name: row.requester_name,
      requested_on: row.requested_on.iso8601,
      days_waiting: row.days_waiting,
      has_approver: row.has_approver,
    }
  end
end
