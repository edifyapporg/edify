module EdifyMcp
  module Tools
    # Lists the unanswered requests to join any ward with AccessRequests::Pending, so a site admin can see which are
    # stuck. Only site admins see or can call it (EdifyMcp::Server::ADMIN_TOOLS), and it checks AccessRequestPolicy
    # too. It reaches across wards, so it returns only what "Admin tools" in dev/api.md allows. It has no API endpoint.
    class ListAccessRequests < Tool
      tool_name "list_access_requests"
      title "List pending access requests"
      description <<~DESC.squish
        For site admins: lists the requests to join a ward that nobody has approved or rejected, in every ward, not
        only the admin's own. Each gives unit_name (the ward), requester_name, requested_on, days_waiting and
        has_approver: whether the ward has a user with the bishopric role, the only ones who are told of a request and
        can answer it on the website. A request with has_approver false is stuck until a site admin helps; those come
        first, then the rest, each group longest waiting first. A request with has_approver true that has waited many
        days may need a reminder to that ward's bishopric. total is how many requests are pending; when it is more
        than limit, some are left out. This tool only lists requests and can't answer them: a site admin does that on
        the Edify website. It needs a site admin.
      DESC
      input_schema(
        properties: {
          limit: {
            type: "integer", minimum: 1, maximum: ::AccessRequests::Pending::MAX_LIMIT,
            description: "Most requests to return. Default #{::AccessRequests::Pending::DEFAULT_LIMIT}."
          },
        },
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, limit: ::AccessRequests::Pending::DEFAULT_LIMIT)
          log_call(server_context, { limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::AccessRequest, :index?)

          rows = ::AccessRequests::Pending.new.call
          respond_with(limit: limit, total: rows.size,
                       access_requests: rows.first(limit).map { ::PendingAccessRequestSerializer.call(it) })
        end
      end
    end
  end
end
