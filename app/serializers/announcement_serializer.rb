# An entry on the What's New page. See docs/api.md.
class AnnouncementSerializer
  # @param announcement [Announcement]
  # @return [Hash]
  def self.call(announcement)
    {
      announcement_type: announcement.announcement_type,
      name: announcement.name,
      description: announcement.description,
      published_at: announcement.published_at&.iso8601,
    }
  end
end
