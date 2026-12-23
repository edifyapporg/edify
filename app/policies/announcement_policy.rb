# Announcements are the What's New page, which every user sees. Only site admins write them, in Madmin or with the
# add_announcement MCP tool; ApplicationPolicy's default would let any bishopric do it.
class AnnouncementPolicy < ApplicationPolicy
  def create?
    user.admin?
  end
end
