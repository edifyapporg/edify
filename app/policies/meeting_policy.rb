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
    user.meeting_deleter?
  end

  # Choosing a meeting's scheduler, the bishopric member who finds its speakers, when creating or changing the meeting,
  # in the web app as through the API: the bishopric and clerks only, unlike its other details, so a music leader can't
  # assign or reassign speaker planning.
  def change_scheduler?
    user.meeting_deleter?
  end

  def music?
    index?
  end

  def list_viewed?
    index?
  end

  def edit_contributors?
    user.present?
  end

  def update_contributors?
    edit_contributors?
  end

  # Every song at once, on the meeting's page: whoever may add, change and remove songs (SongPolicy).
  def edit_music?
    user.music_editor?
  end

  def update_music?
    edit_music?
  end
end
