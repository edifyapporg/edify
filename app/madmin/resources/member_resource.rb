class MemberResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :name
  attribute :gender, index: true
  attribute :birth_year, index: true
  attribute :phone_number
  attribute :email
  attribute :created_at, form: false
  attribute :updated_at, form: false
  attribute :synced_on, index: true

  # Associations
  attribute :talks
  attribute :unit, index: true

  # Uncomment this to customize the display name of records in the admin area.
  def self.display_name(record)
    record.name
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
