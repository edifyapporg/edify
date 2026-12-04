class NoteResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :date, index: true
  attribute :content
  attribute :created_at, form: false
  attribute :updated_at, form: false

  # Associations
  attribute :member, index: true

  # Uncomment this to customize the display name of records in the admin area.
  # def self.display_name(record)
  #   record.name
  # end

  def self.default_sort_column
    "date"
  end

  def self.default_sort_direction
    "desc"
  end
end
