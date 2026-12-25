class AccessRequestPolicy < ApplicationPolicy
  # For the admin-only list_access_requests MCP tool, which lists every ward's requests.
  def index?
    user.admin?
  end

  def new?
    user.needs_onboarding?
  end

  def create?
    new?
  end

  def review?
    approve?
  end

  def approve?
    user.unit_admin? &&
      user.unit_id == record.unit_id
  end

  def reject?
    approve?
  end

  def destroy?
    approve?
  end
end
