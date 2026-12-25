module AnnouncementsHelper
  def unread_announcements(user)
    last_announcement = Announcement.current.first
    return if last_announcement.nil?

    # Highlight announcements for anyone not logged in, cuz tempting
    if user.nil? ||
       user.announcements_last_read_at.nil? ||
       user.announcements_last_read_at < last_announcement.published_at
      "unread-announcements"
    end
  end

  # @param published_at [ActiveSupport::TimeWithZone]
  # @return [String] "Dec 23", or "Dec 23, 2026" in any other year
  def announcement_date(published_at)
    published_at.strftime(published_at.year == Time.current.year ? "%b %d" : "%b %d, %Y")
  end

  def announcement_class(type)
    {
      "new" => "text-success",
      "update" => "text-warning",
      "fix" => "text-danger",
    }.fetch(type, "text-success")
  end
end
