# For the admin-only get_system_status MCP tool. It has no record: authorize :system_status.
class SystemStatusPolicy < ApplicationPolicy
  def show?
    user.admin?
  end
end
