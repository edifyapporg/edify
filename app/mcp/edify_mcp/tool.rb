module EdifyMcp
  # Base for Edify's MCP tools. Each tool runs as the user who owns the API token, sees only that user's unit, is
  # authorized with the same Pundit policies as the API, and is logged with its arguments. Tools that change anything
  # also need the token's write scope (see dev/api.md).
  class Tool < ::MCP::Tool
    ISO_DATE_PATTERN = /\A\d{4}-\d{2}-\d{2}\z/
    # Schema properties every talk write tool shares.
    MEETING_DATE_PROPERTY = {
      type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$", description: "The meeting's date, as YYYY-MM-DD."
    }.freeze
    POSITION_PROPERTY = {
      type: "integer", minimum: 1,
      description: "The talk's position in the program, as get_meeting lists it."
    }.freeze
    CURRENT_SPEAKER_PROPERTY = {
      type: "string", minLength: 1,
      description: "The name of the speaker now in that position, as get_meeting shows it. If someone else is " \
                   "there now, nothing changes and the error names the talk there now."
    }.freeze
    DRY_RUN_PROPERTY = {
      type: "boolean", default: true,
      description: "true to preview without saving (the default); false to save, only after the leader confirms."
    }.freeze

    class << self
      private

      # @return [User] the token's owner (TokenVerifier put their id in the subject)
      def current_user(server_context)
        ::User.find(server_context.auth_info.subject)
      end

      # Records who called which tool with what, but never the results, which hold member data.
      def log_call(server_context, arguments)
        auth_info = server_context.auth_info
        ::Rails.logger.info(
          "[mcp] tool=#{tool_name} user_id=#{auth_info.subject} token=#{auth_info.client_id} " \
          "arguments=#{arguments.compact.to_json}"
        )
      end

      # The steps every write tool takes: log the call, check the write scope and the role, and parse the date. The
      # block then runs the write with the user, date and where it came from, and its ApiWrite::Result is the answer.
      # @param arguments [Hash] the tool's arguments, including date
      # @param record [Object] what Pundit authorizes, e.g. ::Talk
      # @param query [Symbol] the policy method, e.g. :create?
      # @yieldparam context [Hash] user:, date:, via: and client:, for the write's keyword arguments
      # @yieldreturn [ApiWrite::Result]
      def write(server_context, arguments, record:, query:)
        log_call(server_context, arguments)
        return read_only unless write_access?(server_context)

        user = current_user(server_context)
        return not_authorized unless authorized?(user, record, query)

        date = parse_date(arguments[:date])
        return respond_with_error("#{arguments[:date]} is not a real date. Use YYYY-MM-DD.") unless date

        result = recording_changes(server_context) do
          yield({ user: user, date: date, via: "mcp", client: server_context.auth_info.client_id })
        end
        result.refused? ? respond_with_error(result.error) : respond_with(result.body)
      end

      # Tells the change history who is making the changes in the block, and through which app. A tool that changes
      # meetings, talks or songs without going through `write` calls this itself.
      # @return [Object] what the block returns
      def recording_changes(server_context, &)
        auth_info = server_context.auth_info
        ::PaperTrail.request(whodunnit: auth_info.subject,
                             controller_info: { via: "mcp", client: auth_info.client_id }, &)
      end

      # @param user [User]
      # @param query [Symbol] the policy method, e.g. :stale?
      # @param record [Object] what Pundit authorizes, e.g. :speaker for a headless policy
      def authorized?(user, record, query)
        ::Pundit.policy!(user, record).public_send(query)
      end

      # Answers with the data both as text, for clients that read only text, and as structured content.
      def respond_with(data)
        ::MCP::Tool::Response.new([{ type: "text", text: data.to_json }], structured_content: data)
      end

      # The schema already checks the shape; this catches dates such as 2026-02-30.
      # @return [Date, nil]
      def parse_date(value)
        ::Date.iso8601(value) if value.match?(ISO_DATE_PATTERN)
      rescue ::Date::Error
        nil
      end

      def respond_with_error(message)
        ::MCP::Tool::Response.new([{ type: "text", text: message }], error: true)
      end

      def not_authorized
        respond_with_error("Your Edify role does not have access to this.")
      end

      # Every token can read. A write tool checks this first and answers with read_only when it is false, as a tool
      # error the assistant can explain, rather than the SDK's require_scopes!, which fails the whole JSON-RPC request.
      def write_access?(server_context)
        server_context.auth_info.scope?("write")
      end

      def read_only
        respond_with_error(
          "This connection to Edify is read-only, so it can't make changes. To allow changes, the leader can " \
          "disconnect this app under Settings > Connected Apps in Edify, connect again and tick the box to let it " \
          "make changes, or, for a personal API token, create one with read and write access under Settings > API " \
          "Tokens."
        )
      end
    end
  end
end
