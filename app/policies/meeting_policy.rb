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

  # The bishopric and clerks, who often set up meetings for the bishopric. Music leaders can create a meeting for its
  # hymns but not delete one. A meeting with talks can't be deleted by anyone (Meeting#talks).
  def destroy?
    user.assigned_to_unit? && (user.bishopric? || user.clerk?)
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
