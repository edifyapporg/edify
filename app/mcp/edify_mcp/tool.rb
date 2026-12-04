module EdifyMcp
  # Base for Edify's MCP tools. Each tool runs as the user who owns the API token, sees only that user's unit, is
  # authorized with the same Pundit policies as the API, and is logged with its arguments. Tools that change anything
  # also need the token's write scope (see docs/api.md).
  class Tool < ::MCP::Tool
    ISO_DATE_PATTERN = /\A\d{4}-\d{2}-\d{2}\z/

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
