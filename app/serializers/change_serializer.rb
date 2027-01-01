# One change to a meeting, talk or song, from Meetings::Changes: when, the name of the leader who made it, through what,
# and the details that changed, as they were and as they became. Never ids, user records or an API token's name. See
# dev/api.md.
class ChangeSerializer
  # @param change [Meetings::Changes::Change]
  # @return [Hash]
  def self.call(change)
    {
      changed_at: change.changed_at.utc.iso8601,
      changed_by: change.changed_by,
      via: change.via,
      app: change.app,
      action: change.action,
      record: change.record,
      date: change.date,
      name: change.name,
      before: change.before,
      after: change.after,
    }
  end
end
