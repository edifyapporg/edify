class Announcement < ApplicationRecord
  TYPES = %w[new fix update].freeze

  after_initialize :set_defaults

  validates :announcement_type, :description, :name, :published_at, presence: true
  validates :announcement_type, inclusion: { in: TYPES }

  # The entries with a name, ignoring case and spaces around it. The MCP tools keep names unique, but Madmin doesn't.
  scope :named, ->(name) { where("lower(trim(name)) = ?", name.squish.downcase) }

  def set_defaults
    self.published_at      ||= Time.zone.now
    self.announcement_type ||= TYPES.first
  end
end
