class SongPolicy < ApplicationPolicy
  # Every role in the unit sees the songs on the meetings index (MeetingPolicy#index?), so every role may ask which
  # have been sung recently.
  def recent?
    user.assigned_to_unit?
  end

  # Adding songs, as importing meetings does, and setting a meeting's songs, as the API does.
  def create?
    user.music_editor?
  end

  def update?
    create?
  end
end
