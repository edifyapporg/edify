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
    after_commit :refresh_meeting_pages, unless: :only_touched?
  end

  private

  # A meeting touched by saving one of its talks or songs changed nothing of its own, and the talk's or song's refresh
  # already covers it.
  def only_touched?
    saved_changes.empty? && !destroyed?
  end

  # A talk or song whose meeting was deleted with it has no unit left to look up; the meeting's own refresh covers it.
  def refresh_meeting_pages
    unit = self.unit
    broadcast_refresh_later_to(*::RefreshesMeetingPages.stream_for(unit)) if unit
  end
end
