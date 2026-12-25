class Announcement < ApplicationRecord
  TYPES = %w[new fix update].freeze
  # How long an entry stays on the What's New page. Older ones are kept, for Madmin and the MCP tools.
  SHOWN_FOR = 6.months

  after_initialize :set_defaults

  validates :announcement_type, :description, :name, :published_at, presence: true
  validates :announcement_type, inclusion: { in: TYPES }

  # The entries on the What's New page, newest first. The unread highlight goes by these too.
  scope :current, -> { where(published_at: SHOWN_FOR.ago..).order(published_at: :desc) }
  # The entries with a name, ignoring case and spaces around it. The MCP tools keep names unique, but Madmin doesn't.
  scope :named, ->(name) { where("lower(trim(name)) = ?", name.squish.downcase) }

  def set_defaults
    self.published_at      ||= Time.zone.now
    self.announcement_type ||= TYPES.first
  end
end
