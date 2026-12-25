module AccessRequests
  # The requests to join a ward that nobody has answered, in every ward, for the list_access_requests MCP tool. Only a
  # ward's bishopric users are told of a request and can answer it, so one to a ward with none waits until a site admin
  # steps in. Those come first, then the rest, each group longest waiting first.
  class Pending
    DEFAULT_LIMIT = 100
    MAX_LIMIT = 500

    # One request. `requester_name` is the only person's name a tool that answers across wards may give (see "Admin
    # tools" in dev/api.md).
    Row = ::Data.define(:unit_name, :requester_name, :requested_on, :days_waiting, :has_approver)

    # @return [Array<Row>] every pending request
    def call
      requests = ::AccessRequest.pending.includes(:unit, :user).order(:created_at, :id).to_a
      without_approver, with_approver = requests.partition { approver_unit_ids.exclude?(it.unit_id) }
      (without_approver + with_approver).map { row(it) }
    end

    private

    def row(request)
      requested_on = request.created_at.to_date
      Row.new(
        unit_name: request.unit_name,
        requester_name: request.user_name.to_s,
        requested_on: requested_on,
        days_waiting: (::Date.current - requested_on).to_i,
        has_approver: approver_unit_ids.include?(request.unit_id)
      )
    end

    # @return [Set<Integer>] the ids of the wards with someone who can answer a request
    def approver_unit_ids
      @approver_unit_ids ||= ::User.approvers.where.not(unit_id: nil).distinct.pluck(:unit_id).to_set
    end
  end
end
