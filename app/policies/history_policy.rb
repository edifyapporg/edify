# Headless policy for the history of changes to a ward's meetings, resolved with `authorize :history, :index?`. It names
# the leader who made each change, so it is for the bishopric and clerks rather than everyone who sees meetings.
class HistoryPolicy < ApplicationPolicy
  def index?
    user.access_to_lcr?
  end
end
