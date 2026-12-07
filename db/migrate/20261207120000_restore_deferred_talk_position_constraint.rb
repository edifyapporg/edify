# The 2022 migration RemoveTalksIndexInFavorOfUniqueConstraint made unique_meeting_id_position a constraint checked at
# commit (DEFERRABLE INITIALLY DEFERRED) in raw SQL, which db/schema.rb couldn't record. Databases built from the schema
# got a plain unique index, checked on every row, so acts_as_list fails there when it moves a talk earlier. This leaves
# every database with the deferred constraint, declared so the schema records it.
class RestoreDeferredTalkPositionConstraint < ActiveRecord::Migration[8.1]
  NAME = "unique_meeting_id_position".freeze

  def up
    constraint = unique_constraints(:talks).find { it.name == NAME }
    # Databases built by migrating, production among them, already have it.
    return if constraint&.deferrable == :deferred

    # A constraint that isn't deferred owns its index, so dropping it drops the index too.
    remove_unique_constraint :talks, name: NAME if constraint
    if index_exists?(:talks, [:meeting_id, :position], name: NAME, unique: true)
      # Turns the existing index into the constraint without rebuilding it.
      add_unique_constraint :talks, deferrable: :deferred, name: NAME, using_index: NAME
    else
      add_unique_constraint :talks, [:meeting_id, :position], deferrable: :deferred, name: NAME
    end
  end

  # Back to the plain unique index that db/schema.rb recorded before this migration.
  def down
    remove_unique_constraint :talks, name: NAME
    add_index :talks, [:meeting_id, :position], unique: true, name: NAME
  end
end
