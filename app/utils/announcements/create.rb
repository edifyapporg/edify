module Announcements
  # Adds an entry to the What's New page, for the add_announcement MCP tool. The caller has already checked the write
  # scope and AnnouncementPolicy#create? (site admins only). The entry is published now, so every user sees it marked
  # unread until visiting the page.
  #
  # An entry with the same name as one already on the page is refused, so a repeated call adds nothing.
  class Create
    # @param user [User] the admin adding the entry
    # @param announcement_type [String] one of Announcement::TYPES
    # @param name [String] the entry's headline
    # @param description [String] the entry's text
    # @param dry_run [Boolean]
    # @param via [String] "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, announcement_type:, name:, description:, dry_run:, via:, client:)
      @user = user
      @announcement_type = announcement_type
      @name = name
      @description = description
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      announcement = ::Announcement.new(announcement_type: announcement_type, name: name.to_s.squish,
                                        description: description.to_s.strip)
      return refused(announcement.errors.full_messages.to_sentence) unless announcement.valid?
      return refused(duplicate_message(announcement)) if duplicate?(announcement)

      commit(announcement) unless dry_run
      after = ::AnnouncementSerializer.call(announcement)
      change = ::ApiWrite.change("create", "announcement", before: nil, after: after)
      ::ApiWrite::Result.new(body: { dry_run: dry_run, changes: [change], announcement: after },
                             error: nil, code: nil, details: {})
    end

    private

    attr_reader :user, :announcement_type, :name, :description, :dry_run, :via, :client

    def duplicate?(announcement)
      ::Announcement.named(announcement.name).exists?
    end

    def duplicate_message(announcement)
      "What's New already has an announcement named #{announcement.name}, so nothing was added. Change it with " \
        "update_announcement or in the admin dashboard, or give this one another name."
    end

    def commit(announcement)
      announcement.save!
      ::ApiWrite.log(via: via, client: client, user: user, action: "create", record: announcement)
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
