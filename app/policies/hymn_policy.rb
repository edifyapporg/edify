# Headless policy for the hymnbook, resolved with `authorize :hymn, :index?`. The hymnbook is public and every role sees
# songs on the meetings index, so every role in a unit may search it.
class HymnPolicy < ApplicationPolicy
  def index?
    user.assigned_to_unit?
  end
end
