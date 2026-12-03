class AccessRequestResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :created_at, form: false
  attribute :updated_at, form: false
  attribute :approved_by
  attribute :approved_at, index: true
  attribute :approved_role, index: true
  attribute :rejected_by
  attribute :rejected_at, index: true

  # Associations
  attribute :unit, index: true
  attribute :user, index: true

  def self.display_name(record)
    "#{record.user.name} for #{record.unit.name}"
  end

  def self.default_sort_column
    "created_at"
  end

  def self.default_sort_direction
    "desc"
  end
end
