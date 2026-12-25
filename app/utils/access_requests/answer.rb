module AccessRequests
  # Approves or rejects a request to join a ward: records the answer and who gave it, and queues the emails that tell
  # the requester and the ward's bishopric. Saving the request gives the requester the role and ward, or takes them
  # away (AccessRequest#conform_user_attributes).
  #
  # The emails are queued here rather than in a model callback, so a later edit to a request sends nothing.
  class Answer
    # @param access_request [AccessRequest]
    # @param answered_by [User]
    def initialize(access_request:, answered_by:)
      @access_request = access_request
      @answered_by = answered_by
    end

    # @param role [String, nil] one of AccessRequest::ASSIGNABLE_ROLES
    # @return [Boolean] false if the request couldn't be saved, such as without a role; its errors say why
    def approve(role:)
      saved = access_request.update(
        approved_at: ::Time.current, approved_by: answered_by.id, approved_role: role,
        rejected_at: nil, rejected_by: nil
      )
      notify(::UnitAccessApprovalJob) if saved
      saved
    end

    # @return [Boolean] false if the request couldn't be saved; its errors say why
    def reject
      saved = access_request.update(
        approved_at: nil, approved_by: nil, approved_role: nil,
        rejected_at: ::Time.current, rejected_by: answered_by.id
      )
      notify(::UnitAccessRejectionJob) if saved
      saved
    end

    private

    attr_reader :access_request, :answered_by

    def notify(job)
      job.perform_later(unit: access_request.unit, user: access_request.user)
    end
  end
end
