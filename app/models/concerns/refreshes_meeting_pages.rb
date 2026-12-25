# Tells a unit's open meeting pages to refresh when one of its meetings, talks or songs changes, whether the change came
# from the web app, the JSON API or MCP.
#
# The broadcast is a Turbo Streams page refresh, which is not a browser reload. A page that hears it fetches a fresh
# copy of itself in the background and morphs the open page to match, changing only the elements that differ; it
# doesn't navigate or go blank. The broadcast carries no data, so what each page shows is still decided by its viewer's
# own permissions.
#
# Turbo debounces refreshes to a stream, so a write that changes several records (setting a meeting's songs, deleting a
# meeting with its songs) sends one refresh, and it skips the refresh on the page whose own request made the change.
# Previews (dry_run) save nothing, so they broadcast nothing.
module RefreshesMeetingPages
  extend ActiveSupport::Concern

  # The streamables a page passes to `turbo_stream_from` to hear refreshes for the unit's meetings. Signed by Turbo, so
  # a page can only listen to the unit it was rendered for.
  # @param unit [Unit]
  # @return [Array]
  def self.stream_for(unit)
    [unit, :meetings]
  end

  included do
    # The transaction whose commit is already to send this record's refresh.
    attr_accessor :refresh_transaction_id
    private :refresh_transaction_id, :refresh_transaction_id=

    after_save :refresh_meeting_pages_on_commit, if: :saved_changes?
    after_destroy :refresh_meeting_pages_on_commit
  end

  private

  # Asked for by each save that changes something, rather than decided once at the commit, when only the last save's
  # changes are known: moving a talk saves it twice, and the second save may change nothing. Sent once for the
  # transaction, and dropped if it is rolled back. Touching a meeting, as saving one of its talks or songs does, runs no
  # save callbacks, so the meeting asks for no refresh of its own; the talk's or song's already covers it.
  def refresh_meeting_pages_on_commit
    transaction = self.class.current_transaction
    return if refresh_transaction_id == transaction.uuid

    self.refresh_transaction_id = transaction.uuid
    transaction.after_commit { refresh_meeting_pages }
  end

  # A talk or song whose meeting was deleted with it has no unit left to look up; the meeting's own refresh covers it.
  def refresh_meeting_pages
    unit = self.unit
    broadcast_refresh_later_to(*::RefreshesMeetingPages.stream_for(unit)) if unit
  end
end
