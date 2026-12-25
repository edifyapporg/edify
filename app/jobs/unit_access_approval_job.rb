class UnitAccessApprovalJob < ::ApplicationJob
  queue_as :default

  # Someone approved into the bishopric is an approver by now, and hears from AccessRequestApprovedNotification only.
  def perform(unit:, user:)
    ::UnitAccessApprovalNotification.with(user: user).deliver(unit.users.approvers.where.not(id: user.id))
    ::AccessRequestApprovedNotification.with(unit: unit).deliver(user)
  end
end
