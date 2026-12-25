module Announcements
  # Changes an entry on the What's New page, for the update_announcement MCP tool. The caller has already checked the
  # write scope and AnnouncementPolicy#update? (site admins only).
  #
  # The entry keeps its published_at, so a correction doesn't mark the page unread again for those who have read it.
  class Update
    # @param user [User] the admin changing the entry
    # @param name [String] the entry's current name
    # @param new_name [String, nil] nil, as for the next two, leaves it as it is
    # @param announcement_type [String, nil] one of Announcement::TYPES
    # @param description [String, nil]
    # @param dry_run [Boolean]
    # @param via [String] "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, name:, dry_run:, via:, client:, new_name: nil, announcement_type: nil, description: nil)
      @user = user
      @entry = NamedEntry.new(name)
      @new_attributes = {
        name: new_name&.squish, announcement_type: announcement_type, description: description&.strip
      }.compact
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      return entry.refusal if entry.refusal

      before = ::AnnouncementSerializer.call(announcement)
      announcement.assign_attributes(new_attributes)
      return refused(announcement.errors.full_messages.to_sentence) unless announcement.valid?
      return refused(name_taken_message) if name_taken?

      changed = announcement.changed?
      commit if changed && !dry_run
      answer(before, changed)
    end

    private

    attr_reader :user, :entry, :new_attributes, :dry_run, :via, :client

    delegate :announcement, to: :entry, private: true

    def name_taken?
      ::Announcement.named(announcement.name).where.not(id: announcement.id).exists?
    end

    def name_taken_message
      "What's New already has another announcement named #{announcement.name}, so nothing was changed."
    end

    def commit
      announcement.save!
      ::ApiWrite.log(via: via, client: client, user: user, action: "update", record: announcement)
    end

    def answer(before, changed)
      after = ::AnnouncementSerializer.call(announcement)
      changes = changed ? [::ApiWrite.change("update", "announcement", before: before, after: after)] : []
      ::ApiWrite::Result.new(body: { dry_run: dry_run, changes: changes, announcement: after },
                             error: nil, code: nil, details: {})
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
