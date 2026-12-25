module EdifyMcp
  module Tools
    # Removes an entry from the What's New page, with Announcements::Destroy. Only site admins see or can call it
    # (EdifyMcp::Server::ADMIN_TOOLS), and it checks AnnouncementPolicy too. It has no API endpoint.
    class DeleteAnnouncement < Tool
      tool_name "delete_announcement"
      title "Delete a What's New announcement"
      description <<~DESC.squish
        Removes an entry from Edify's What's New page for every Edify user, such as one posted before its change was
        live. name is the entry's name, as list_announcements gives it, ignoring case. It can't be undone: adding the
        entry again gives it a new date and marks the page unread again. To correct an entry, use update_announcement
        instead. With dry_run true (the default) nothing is deleted: show the preview, which gives the whole entry,
        and call again with dry_run false only after it is confirmed. A name no entry has is refused. It needs a site
        admin.
      DESC
      input_schema(
        properties: {
          name: { type: "string", minLength: 1, description: "The entry's name." },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["name"],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: true, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(name:, server_context:, dry_run: true)
          log_call(server_context, { name: name, dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Announcement, :destroy?)

          result = ::Announcements::Destroy.call(user: user, name: name, dry_run: dry_run, via: "mcp",
                                                 client: server_context.auth_info.client_id)
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
