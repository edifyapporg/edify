# Clerks keep the ward's speaker records, so they change talks alongside the bishopric.
class TalkPolicy < ApplicationPolicy
  def create?
    user.talk_editor?
  end

  def new?
    create?
  end

  def update?
    user.talk_editor?
  end

  def edit?
    update?
  end

  def destroy?
    user.talk_editor?
  end

  def move?
    update?
  end

  # Moving a talk to another meeting, or back with Undo.
  def reschedule?
    move?
  end

  # The meetings a talk can move to, for the meeting page's "Move to another Sunday" sheet.
  def destinations?
    reschedule?
  end
end
