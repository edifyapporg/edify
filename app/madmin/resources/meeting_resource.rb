class MeetingResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :meeting_type, index: true
  attribute :date, index: true
  attribute :created_at, form: false
  attribute :updated_at, form: false

  # Associations
  attribute :scheduler
  attribute :talks
  attribute :unit, index: true

  def self.display_name(record)
    "#{record.date} #{record.meeting_type.humanize}"
  end

  # Uncomment this to customize the default sort column and direction.
  def self.default_sort_column
    "date"
  end

  def self.default_sort_direction
    "desc"
  end
end
