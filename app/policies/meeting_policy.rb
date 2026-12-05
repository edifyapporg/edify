class MeetingPolicy < ApplicationPolicy
  def index?
    user.assigned_to_unit?
  end

  def show?
    user.assigned_to_unit?
  end

  def create?
    user.meeting_editor?
  end

  def new?
    user.meeting_editor?
  end

  def update?
    user.meeting_editor?
  end

  def edit?
    user.meeting_editor?
  end

  # Only the bishopric, as before this was defined (it was ApplicationPolicy's default). Clerks and music leaders can
  # create a meeting but not delete one.
  def destroy?
    user.unit_admin?
  end

  def music?
    index?
  end

  def edit_contributors?
    user.present?
  end

  def update_contributors?
    edit_contributors?
  end
end
