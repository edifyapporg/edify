module EdifyMcp
  module Tools
    # Adds an entry to the What's New page, with Announcements::Create. Only site admins see or can call it: the server
    # lists it for them alone (EdifyMcp::Server.tools_for), and the tool checks AnnouncementPolicy too. It has no API
    # endpoint.
    class AddAnnouncement < Tool
      tool_name "add_announcement"
      title "Add a What's New announcement"
      description <<~DESC.squish
        Adds an entry to Edify's What's New page, which every Edify user sees, in every ward, and which is marked
        unread for each of them until they visit it. Use it to tell leaders about a new feature, an improvement or a
        fix. announcement_type is "new" for a new feature, "update" for a change to an existing one, or "fix" for a bug
        fix. Call list_announcements first, so the entry doesn't repeat one already there and reads like the others.
        name is a short headline, and description is plain text written for ward leaders, not developers: a blank line
        starts a new paragraph, and Markdown is not formatted. The entry is dated now. Never include member names or
        other ward data. An entry with the same name as one already on the page is refused. With dry_run true (the
        default) nothing is saved: show the preview, and call again with dry_run false only after it is confirmed. It
        needs a site admin.
      DESC
      input_schema(
        properties: {
          announcement_type: {
            type: "string", enum: ::Announcement::TYPES,
            description: '"new" for a new feature, "update" for a change to one, or "fix" for a bug fix.'
          },
          name: { type: "string", minLength: 1, maxLength: 200, description: "A short headline." },
          description: {
            type: "string", minLength: 1,
            description: "The announcement's text, for ward leaders. Plain text; a blank line starts a new paragraph."
          },
          dry_run: DRY_RUN_PROPERTY,
        },
        required: ["announcement_type", "name", "description"],
        additionalProperties: false
      )
      annotations(read_only_hint: false, destructive_hint: false, idempotent_hint: false, open_world_hint: false)

      class << self
        def call(announcement_type:, name:, description:, server_context:, dry_run: true)
          log_call(server_context, { announcement_type: announcement_type, name: name, dry_run: dry_run })
          return read_only unless write_access?(server_context)

          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Announcement, :create?)

          result = ::Announcements::Create.call(user: user, announcement_type: announcement_type, name: name,
                                                description: description, dry_run: dry_run, via: "mcp",
                                                client: server_context.auth_info.client_id)
          result.refused? ? respond_with_error(result.error) : respond_with(result.body)
        end
      end
    end
  end
end
