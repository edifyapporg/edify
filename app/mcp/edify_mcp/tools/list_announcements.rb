module EdifyMcp
  module Tools
    # Lists the What's New page's entries, newest first, so an assistant can see what is already there before
    # add_announcement. Like add_announcement it is for site admins only (EdifyMcp::Server::ADMIN_TOOLS), and checks
    # AnnouncementPolicy too. It has no API endpoint.
    class ListAnnouncements < Tool
      DEFAULT_LIMIT = 20
      MAX_LIMIT = 100

      tool_name "list_announcements"
      title "List What's New announcements"
      description <<~DESC.squish
        Lists every entry written for Edify's What's New page, newest first, each with its announcement_type ("new", "update"
        or "fix"), name, description and published_at. Call it before add_announcement, to see whether an entry
        already covers the change, whether the change follows up an earlier entry (then it is an "update"), and how
        long entries usually are and how they are worded. Entries more than six months old are still listed here, but the
        page no longer shows them, so there is no need to delete an entry for its age. It needs a site admin.
      DESC
      input_schema(
        properties: {
          limit: {
            type: "integer", minimum: 1, maximum: MAX_LIMIT,
            description: "Most entries to return, newest first. Default #{DEFAULT_LIMIT}."
          },
        },
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, limit: DEFAULT_LIMIT)
          log_call(server_context, { limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Announcement, :index?)

          announcements = ::Announcement.order(published_at: :desc, id: :desc).limit(limit)
          respond_with(limit: limit, announcements: announcements.map { ::AnnouncementSerializer.call(it) })
        end
      end
    end
  end
end
