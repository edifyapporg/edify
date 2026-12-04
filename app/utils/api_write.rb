# What every API write endpoint and MCP write tool shares (docs/api.md, "Writes"): the outcome of a write, the answer
# it gives whether previewed or committed, and the log line for a committed one.
module ApiWrite
  # A write's outcome: the body to answer with, or the message explaining why it was refused.
  Result = ::Data.define(:body, :error) do
    # @param message [String] written for a person, as invalid_request messages are
    def self.refused(message)
      new(body: nil, error: message)
    end

    # @param dry_run [Boolean]
    # @param changes [Array<Hash>] built with ApiWrite.change
    # @param meeting [Meeting] the affected meeting as it would look afterwards, or now looks
    def self.answered(dry_run:, changes:, meeting:)
      new(body: { dry_run: dry_run, changes: changes, meeting: ::MeetingSerializer.call(meeting) }, error: nil)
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
  def change(action, record, before:, after:)
    { action: action, record: record, before: before, after: after }
  end

  # Records a committed write: who made it, through which token or app, and the record's id. Never member data.
  # @param via [String] "api" or "mcp"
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
