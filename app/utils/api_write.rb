# What every API write endpoint and MCP write tool shares (docs/api.md, "Writes"): the outcome of a write, the answer
# it gives whether previewed or committed, and the log line for a committed one.
module ApiWrite
  # Why a write can be refused, by error code, with the HTTP status the API answers it with.
  REFUSAL_STATUSES = {
    invalid_request: :unprocessable_content,
    not_found: :not_found,
    conflict: :conflict,
  }.freeze

  # A write's outcome: the body to answer with, or the message explaining why it was refused, with its code and any
  # details for the error body (such as the talk now in a position, for a conflict).
  Result = ::Data.define(:body, :error, :code, :details) do
    # @param message [String] written for a person, as invalid_request messages are
    # @param code [Symbol] a key of REFUSAL_STATUSES
    # @param details [Hash] added to the error body
    def self.refused(message, code: :invalid_request, details: {})
      new(body: nil, error: message, code: code, details: details)
    end

    # @param dry_run [Boolean]
    # @param changes [Array<Hash>] built with ApiWrite.change
    # @param meeting [Meeting, nil] the affected meeting as it would look afterwards, or now looks; nil once deleted
    def self.answered(dry_run:, changes:, meeting:)
      new(body: { dry_run: dry_run, changes: changes, meeting: meeting && ::MeetingSerializer.call(meeting) },
          error: nil, code: nil, details: {})
    end

    def refused?
      !error.nil?
    end
  end

  module_function

  # @param action [String] create, update or destroy
  # @param record [String] what changed, e.g. "meeting" or "talk"
  # @param before [Hash, nil] serialized, or nil when the record doesn't exist before the write
  # @param after [Hash, nil] serialized, or nil when the record doesn't exist after it
  # @param details [Hash] anything else the change reports, such as a talk's member_match
  def change(action, record, before:, after:, **details)
    { action: action, record: record, before: before, after: after, **details }
  end

  # Records a committed write: who made it, through which token or app, and the record's id. Never member data.
  # @param via [String] "api", "mcp" or "web"
  # @param client [String] the API token ("api_token:12") or OAuth app uid the write came through
  # @param user [User]
  # @param action [String]
  # @param record [ActiveRecord::Base]
  def log(via:, client:, user:, action:, record:)
    ::Rails.logger.info(
      "[write] via=#{via} client=#{client} user_id=#{user.id} action=#{action} " \
      "#{record.model_name.element}_id=#{record.id}"
    )
  end
end
