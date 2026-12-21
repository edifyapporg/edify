# Edify's MCP endpoint (#322), for AI assistants answering leaders' questions. The MCP SDK's transport handles the
# protocol and the bearer token; see EdifyMcp::Server. Each POST is self-contained and answered with plain JSON.
class McpController < ActionController::API
  REQUESTS_PER_MINUTE = 60
  # The rate limit's window. Its length also appears in words, as "a minute", in the 429 message below, in
  # EdifyMcp::Server::INSTRUCTIONS and in docs/api.md; update those along with it.
  WINDOW = 1.minute

  # The transport reads the raw request body, so Rails' copy of the JSON-RPC body under an "mcp" key is never used,
  # and it would put the tool arguments in the request log a second time, past the filter on params.arguments.
  wrap_parameters false

  # Counted per token (hashed), so one assistant's burst does not slow another leader's.
  rate_limit to: REQUESTS_PER_MINUTE,
             within: WINDOW,
             by: -> { ::Digest::SHA256.hexdigest(request.authorization.to_s) },
             with: -> { rate_limited },
             store: ::Rails.cache

  # GET, POST and DELETE /mcp. The transport answers GET and DELETE itself, since a stateless server has no streams
  # or sessions to open or end.
  def handle
    status, headers, body = ::EdifyMcp::Server.transport(request).handle_request(request)

    headers.each { |name, value| response.set_header(name, value) }
    self.status = status
    self.response_body = body
  end

  private

  # Retry-After is the whole window, the longest a client could have to wait, since the limit doesn't say when the
  # current minute ends.
  def rate_limited
    response.set_header("Retry-After", WINDOW.to_i.to_s)
    render status: :too_many_requests, json: {
      jsonrpc: "2.0", id: nil,
      error: { code: -32_000, message: "Too many requests. Wait a minute and try again." },
    }
  end
end
