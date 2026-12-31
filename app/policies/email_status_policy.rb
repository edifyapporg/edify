# For the admin-only get_email_status MCP tool. It has no record: authorize :email_status.
class EmailStatusPolicy < ApplicationPolicy
  def show?
    user.admin?
  end
end
