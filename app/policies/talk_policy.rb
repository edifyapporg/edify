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
end
