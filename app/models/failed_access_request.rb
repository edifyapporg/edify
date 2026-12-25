# A request to join a ward that couldn't be made (AccessRequests::Submission), kept so site admins can see how often
# that happens and why (SystemStatus). FailedAccessRequestSweepJob deletes it after RETENTION. The database deletes a
# user's rows with the user.
class FailedAccessRequest < ApplicationRecord
  RETENTION = 90.days

  belongs_to :user
  # The ward asked for, or nil when no ward had the name typed.
  belongs_to :unit, optional: true

  enum :reason, {
    email_not_on_list: "email_not_on_list",
    ward_has_no_members: "ward_has_no_members",
    ward_not_found: "ward_not_found",
  }, validate: true
end
