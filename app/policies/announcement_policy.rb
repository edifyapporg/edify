# Announcements are the What's New page, which every user sees. Only site admins write them, in Madmin or with the
# announcement MCP tools; ApplicationPolicy's default would let any bishopric do it.
class AnnouncementPolicy < ApplicationPolicy
  # For the admin-only list_announcements MCP tool. The What's New page itself is public and doesn't authorize.
  def index?
    user.admin?
  end

  def create?
    user.admin?
  end

  def update?
    user.admin?
  end

  def destroy?
    user.admin?
  end
end
