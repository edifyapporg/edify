module EdifyMcp
  module Tools
    # Lists every ward in Edify with Units::Overview, so a site admin can see which ones need help. Only site admins
    # see or can call it (EdifyMcp::Server::ADMIN_TOOLS), and it checks UnitPolicy too. Unlike the leaders' tools it
    # reaches across wards, so it returns only what "Admin tools" in dev/api.md allows. It has no API endpoint.
    class ListUnits < Tool
      tool_name "list_units"
      title "List every ward"
      description <<~DESC.squish
        For site admins: lists every ward in Edify, not only the admin's own, in counts and dates, to show which wards
        need help. Wards with a flag come first, then the rest, each group by name. flags lists what may be wrong:
        "no_bishopric" (no user has the bishopric role, so nobody in the ward can approve a request for access),
        "never_imported" (its membership has never been imported) and "nothing_planned" (it has no meeting after
        today). created_on is the date the ward was set up in Edify: a ward created in the last few days normally has
        the last two flags, while an older one with them may be stuck. users_by_role counts the ward's users by Edify
        role, with no_role for those without one. member_count is the members still in the ward as of its last
        membership import, on last_imported_on (null if never). future_meeting_count is its meetings after today.
        last_active_on is the last day anyone viewed the ward's meetings list or changed a meeting, talk or song (null
        if never). It is an estimate, since Edify doesn't record sign-ins: views are known only since December 23,
        2026, looking only at other pages doesn't count, and a site admin viewing the list while impersonating a leader
        does. total is how many wards there are; when it is more than limit, some are left out. It gives no names of
        members or users. It needs a site admin.
      DESC
      input_schema(
        properties: {
          limit: {
            type: "integer", minimum: 1, maximum: ::Units::Overview::MAX_LIMIT,
            description: "Most wards to return. Default #{::Units::Overview::DEFAULT_LIMIT}."
          },
        },
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, limit: ::Units::Overview::DEFAULT_LIMIT)
          log_call(server_context, { limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Unit, :index?)

          rows = ::Units::Overview.new.call
          respond_with(limit: limit, total: rows.size,
                       units: rows.first(limit).map { ::UnitOverviewSerializer.call(it) })
        end
      end
    end
  end
end
