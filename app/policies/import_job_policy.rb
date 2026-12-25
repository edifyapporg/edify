class ImportJobPolicy < ApplicationPolicy
  # For the admin-only list_import_jobs MCP tool, which lists every ward's imports. index? is a ward's own Imports page.
  def index_every_unit?
    user.admin?
  end

  def new?
    user.access_to_lcr?
  end

  def create?
    new?
  end

  def destroy?
    new?
  end
end
