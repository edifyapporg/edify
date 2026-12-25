class AccessRequestResource < Madmin::Resource
  # Attributes
  attribute :id, form: false
  attribute :created_at, form: false
  attribute :updated_at, form: false
  # The answer is set only by the Approve and Reject buttons, which also email the requester and the ward's bishopric.
  attribute :approved_by, form: false
  attribute :approved_at, form: false, index: true
  attribute :approved_role, form: false, index: true
  attribute :rejected_by, form: false
  attribute :rejected_at, form: false, index: true

  # Associations
  attribute :unit, index: true
  attribute :user, index: true

  member_action do |access_request|
    render "madmin/access_requests/answer", access_request: access_request if access_request.pending?
  end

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
