module EdifyMcp
  module Tools
    # Lists the members whose speaking invitations are paused, with the roster, policy and serializer search_members
    # uses. It has no API endpoint yet.
    class ListPausedMembers < Tool
      DEFAULT_LIMIT = 50
      LIMIT_RANGE = (1..200)

      tool_name "list_paused_members"
      title "List members whose invitations are paused"
      description <<~DESC.squish
        Lists the ward members whose speaking invitations are paused now, those whose pause ends soonest first. Each
        result gives what search_members gives: the member's name, gender, age group and band, the pause's last day
        (paused_until), when it was set (paused_on) and the name of the leader who set it (paused_by, null if that
        isn't known). total counts them all, beyond the limit. These members are left out of list_stale_speakers
        until the pause ends. Use it to answer whose invitations are paused, or whose pause ends soon. To check one
        member, use search_members; to change a pause, pause_invitations. It needs a bishopric or clerk role.
      DESC
      input_schema(
        properties: {
          limit: {
            type: "integer", minimum: LIMIT_RANGE.min, maximum: LIMIT_RANGE.max,
            description: "Most members to return. Default #{DEFAULT_LIMIT}."
          },
        },
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, limit: DEFAULT_LIMIT)
          log_call(server_context, { limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Member, :index?)

          paused = user.unit.visible_members_for(user).paused
          members = paused.order(:paused_until, :name).limit(limit).includes(::MemberSerializer::PRELOAD)
          respond_with(limit: limit, total: paused.count, members: members.map { ::MemberSerializer.call(it) })
        end
      end
    end
  end
end
