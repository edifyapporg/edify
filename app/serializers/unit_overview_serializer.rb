# One ward in the list_units MCP tool's answer to a site admin: counts and dates only. See "Admin tools" in dev/api.md
# for what a tool that reaches across wards may return.
class UnitOverviewSerializer
  # @param row [Units::Overview::Row]
  # @return [Hash]
  def self.call(row)
    {
      name: row.name,
      created_on: row.created_on.iso8601,
      flags: row.flags,
      users_by_role: row.users_by_role,
      member_count: row.member_count,
      last_imported_on: row.last_imported_on&.iso8601,
      future_meeting_count: row.future_meeting_count,
      last_active_on: row.last_active_on&.iso8601,
    }
  end
end
