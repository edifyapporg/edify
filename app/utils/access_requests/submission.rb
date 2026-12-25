module AccessRequests
  # A user's request to join a ward, by the name the user typed. The user's email must be on the ward's member list,
  # which keeps strangers from sending requests to a bishopric. When the request can't be made, #failure says why:
  # one of FailedAccessRequest.reasons.
  class Submission
    attr_reader :user, :unit_name, :failure

    # @param user [User]
    # @param unit_name [String, nil]
    def initialize(user:, unit_name: nil)
      @user = user
      @unit_name = unit_name
    end

    # Records the request and queues the emails to the ward's bishopric, or records why it couldn't be made.
    # @return [Boolean] false if the request couldn't be made
    def submit
      @failure = find_failure
      if failure
        ::FailedAccessRequest.create!(user: user, unit: unit, reason: failure)
        return false
      end

      # A user whose request was rejected may ask again, of the same ward or another. A user has one request, so the
      # rejected one goes first.
      user.access_request&.destroy!
      unit.access_requests.create!(user: user)
      ::UnitAccessRequestJob.perform_later(unit: unit, user: user)
      true
    end

    # @return [Unit, nil]
    def unit
      @unit ||= ::Unit.find_by_typed_name(unit_name)
    end

    private

    def find_failure
      return :ward_not_found if unit.nil?
      return :ward_has_no_members if unit.members.none?

      :email_not_on_list unless unit.members.exists?(["lower(email) = lower(?)", user.email])
    end
  end
end
