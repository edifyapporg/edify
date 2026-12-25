# Requests to join a ward that couldn't be made, so a site admin can see how often that happens and why. `reason` is one
# of the failures AccessRequests::Submission gives. `unit_id` is null when no ward had the name typed. Neither the name
# typed nor the user's email is stored.
#
# A user's rows go when the user is deleted, and a deleted ward's rows lose the ward. The deployed code doesn't use the
# table, so adding it is safe. Rolling back drops it.
class CreateFailedAccessRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :failed_access_requests do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :unit, foreign_key: { on_delete: :nullify }
      t.string :reason, null: false
      # Rows never change, so there is no updated_at. The index is for counting recent rows and deleting old ones.
      t.datetime :created_at, null: false, index: true
    end
  end
end
