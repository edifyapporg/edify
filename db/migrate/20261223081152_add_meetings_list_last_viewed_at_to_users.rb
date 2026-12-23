# When each user last viewed the meetings list, so the list can flash the meetings changed since then. A nullable column
# with no default, so adding it doesn't rewrite the table, and it's safe with the deployed code, which doesn't read it.
# Rolling back drops it.
class AddMeetingsListLastViewedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :meetings_list_last_viewed_at, :datetime
  end
end
