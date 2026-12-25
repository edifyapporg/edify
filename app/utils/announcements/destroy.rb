module Announcements
  # Removes an entry from the What's New page, for the delete_announcement MCP tool. The caller has already checked the
  # write scope and AnnouncementPolicy#destroy? (site admins only). It can't be undone, so the preview gives the whole
  # entry.
  class Destroy
    # @param user [User] the admin removing the entry
    # @param name [String] the entry's name
    # @param dry_run [Boolean]
    # @param via [String] "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, name:, dry_run:, via:, client:)
      @user = user
      @entry = NamedEntry.new(name)
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      return entry.refusal if entry.refusal

      before = ::AnnouncementSerializer.call(announcement)
      commit unless dry_run
      change = ::ApiWrite.change("destroy", "announcement", before: before, after: nil)
      ::ApiWrite::Result.new(body: { dry_run: dry_run, changes: [change], announcement: nil },
                             error: nil, code: nil, details: {})
    end

    private

    attr_reader :user, :entry, :dry_run, :via, :client

    delegate :announcement, to: :entry, private: true

    def commit
      announcement.destroy!
      ::ApiWrite.log(via: via, client: client, user: user, action: "destroy", record: announcement)
    end
  end
end
