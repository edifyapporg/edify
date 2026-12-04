class AnnouncementResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :published_at, index: true
  attribute :announcement_type, index: true
  attribute :name
  attribute :description
  attribute :created_at, form: false
  attribute :updated_at, form: false

  # Associations

  def self.display_name(record)
    record.name
  end

  def self.default_sort_column
    "published_at"
  end

  def self.default_sort_direction
    "desc"
  end
end
