module EdifyMcp
  module Tools
    # The MCP counterpart of POST /api/v1/members/pause, sharing Members::PauseInvitations and its answer.
    class PauseInvitations < Tool
      tool_name "pause_invitations"
      title "Pause speaking invitations"
      description <<~DESC.squish
        Pauses suggestions to invite one ward member to speak until a date, or ends a pause, as the Pause Invitations
        buttons on a member's page in Edify do. A paused member is left out of list_stale_speakers until the pause ends.
        Use it when a leader says someone shouldn't be asked for a while, such as after a new baby or during an
        illness. Name the member exactly as search_members gives the name. The pause may run at most two years. It
        needs a bishopric role. With dry_run true (the default) nothing is saved: show the leader the preview, and call
        again with dry_run false only after the leader confirms. The answer gives only the member's name and the pause
        date.
      DESC
      input_schema(
        properties: {
          member: {
            type: "string", minLength: 1,
            description: 'The member\'s name as search_members gives it, such as "Smith, Jane".'
          },
          paused_until: {
            type: ["string", "null"], pattern: "^\\d{4}-\\d{2}-\\d{2}$",
            description: "The last day of the pause, as YYYY-MM-DD, after today; or null to end the pause."
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["member", "paused_until"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(member:, paused_until:, server_context:, dry_run: true)
          log_call(server_context, { member: member, paused_until: paused_until, dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Member, :update?)

          date = paused_until && parse_date(paused_until)
          return respond_with_error("#{paused_until} is not a real date. Use YYYY-MM-DD.") if paused_until && !date

          result = ::Members::PauseInvitations.call(user: user, member: member, paused_until: date, dry_run: dry_run,
                                                    via: "mcp", client: server_context.auth_info.client_id)
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
