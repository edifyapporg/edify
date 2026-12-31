# The history of changes to records, in the table the PaperTrail gem expects. Each row is one change: `event` is create,
# update or destroy, `object` is the record before it, and `object_changes` is each changed attribute's old and new
# value. `whodunnit` is the id of the user who made it, a string as PaperTrail has it.
#
# `via` and `client` are Edify's own, as in ApiWrite.log: how the change was made ("web", "api" or "mcp"), and the API
# token or OAuth app it came through.
#
# There is no foreign key to the record or the user, so a version outlives both. The deployed code doesn't use the
# table, so adding it is safe. Rolling back drops it.
class CreateVersions < ActiveRecord::Migration[8.1]
  def change
    create_table :versions do |t|
      t.string :item_type, null: false
      t.bigint :item_id, null: false
      t.string :event, null: false
      t.string :whodunnit
      t.string :via
      t.string :client
      t.jsonb :object
      t.jsonb :object_changes
      # Rows never change, so there is no updated_at.
      t.datetime :created_at, null: false

      # For one record's history, in order.
      t.index [:item_type, :item_id, :created_at]
    end
  end
end
