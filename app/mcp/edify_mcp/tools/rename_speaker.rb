module EdifyMcp
  module Tools
    # Renames a speaker on every talk that gives the name and matches no member, with Talks::RenameSpeaker. It has no
    # API endpoint yet.
    class RenameSpeaker < Tool
      tool_name "rename_speaker"
      title "Rename an unmatched speaker"
      description <<~DESC.squish
        Changes one speaker name to another on every talk in the ward that gives it and matches no member, so those
        talks count toward the member's speaking history. Use it for the names list_unmatched_speakers lists, giving
        speaker exactly as it lists the name and new_speaker as the member's name, "Last, First", as search_members
        shows it. Talks already linked to a member are left alone. The answer lists each talk that changes, with its
        meeting date, and member_match says whether the new name matches one member of the ward, none, or several;
        with none, the talks stay unmatched, and a name several members share links only to the one still in the ward, if just one is. Confirm with the leader who the speaker was before
        renaming: a name such as "Bro. Smith" may mean different people on different dates, and then each talk is
        changed with update_talk instead. With dry_run true (the default) nothing is saved: show the leader the
        preview, and call again with dry_run false only after the leader confirms. It needs a bishopric or clerk
        role.
      DESC
      input_schema(
        properties: {
          speaker: {
            type: "string", minLength: 1, description: "The speaker name as the talks give it now."
          },
          new_speaker: {
            type: "string", minLength: 1, description: "The name to give the talks instead, as Last, First."
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["speaker", "new_speaker"],
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(speaker:, new_speaker:, server_context:, dry_run: true)
          log_call(server_context, { speaker: speaker, new_speaker: new_speaker, dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Talk, :update?)

          result = recording_changes(server_context) do
            ::Talks::RenameSpeaker.call(user: user, speaker: speaker, new_speaker: new_speaker, dry_run: dry_run,
                                        via: "mcp", client: server_context.auth_info.client_id)
          end
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
