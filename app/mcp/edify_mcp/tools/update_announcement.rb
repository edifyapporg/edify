module EdifyMcp
  module Tools
    # Corrects an entry on the What's New page, with Announcements::Update. Only site admins see or can call it
    # (EdifyMcp::Server::ADMIN_TOOLS), and it checks AnnouncementPolicy too. It has no API endpoint.
    class UpdateAnnouncement < Tool
      tool_name "update_announcement"
      title "Change a What's New announcement"
      description <<~DESC.squish
        Corrects an entry on Edify's What's New page, which every Edify user sees, in every ward: its type, its name
        or its description. name is the entry's current name, as list_announcements gives it, ignoring case. Give only
        what changes: new_name, announcement_type or description, which replaces the whole text. Anything left out
        stays as it is. The entry keeps its date and is not marked unread again, so users who have already read the
        page won't notice the change: to tell leaders about something new, use add_announcement instead. Write it as
        add_announcement asks, in plain text for ward leaders, with no member names or other ward data. A new_name
        another entry has is refused. With dry_run true (the default) nothing is saved: show the preview, and call
        again with dry_run false only after it is confirmed. It needs a site admin.
      DESC
      input_schema(
        properties: {
          name: { type: "string", minLength: 1, description: "The entry's current name." },
          new_name: { type: "string", minLength: 1, maxLength: 200, description: "The entry's new headline." },
          announcement_type: {
            type: "string", enum: ::Announcement::TYPES,
            description: '"new" for a new feature, "update" for a change to one, or "fix" for a bug fix.'
          },
          description: {
            type: "string", minLength: 1,
            description: "The entry's whole new text. Plain text; a blank line starts a new paragraph."
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["name"],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(name:, server_context:, dry_run: true, **fields)
          log_call(server_context, { name: name, **fields.except(:description), dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Announcement, :update?)

          result = ::Announcements::Update.call(user: user, name: name, **fields, dry_run: dry_run, via: "mcp",
                                                client: server_context.auth_info.client_id)
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
