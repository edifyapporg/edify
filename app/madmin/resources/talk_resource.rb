class TalkResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :purpose, index: true
  attribute :topic, index: true
  attribute :created_at, form: false
  attribute :updated_at, form: false
  attribute :speaker_name, index: true

  # Associations
  attribute :member
  attribute :meeting, index: true

  def self.display_name(record)
    "#{record.speaker_name}, #{record.meeting.date}"
  end

  # Uncomment this to customize the default sort column and direction.
  # def self.default_sort_column
  #   "created_at"
  # end
  #
  # def self.default_sort_direction
  #   "desc"
  # end
end
