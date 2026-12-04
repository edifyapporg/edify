class ImportJobResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :status, index: true
  attribute :status_text
  attribute :row_count, form: false, index: true
  attribute :succeeded_count, form: false, index: true
  attribute :failed_count, form: false, index: true
  attribute :ignored_count, form: false
  attribute :started_at
  attribute :elapsed_seconds
  attribute :error_message
  attribute :logs, index: false
  attribute :created_at, form: false
  attribute :updated_at, form: false
  attribute :raw_data, index: false

  # Associations
  attribute :unit, index: true
  attribute :owner, index: true

  def self.display_name(record)
    "#{record.unit.name} import of #{record.created_at.to_date}"
  end

  def self.default_sort_column
    "created_at"
  end

  def self.default_sort_direction
    "desc"
  end
end
