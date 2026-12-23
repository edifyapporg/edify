# For browser specs of the meetings list's flash.
module ListViewHelpers
  # The browser reports a view of the meetings list once the list shows (meetings_controller.js), after the page has
  # loaded. Waits until the user's view is recorded at or after the given time.
  def wait_for_list_view_after(user, time)
    Timeout.timeout(Capybara.default_max_wait_time) do
      sleep 0.05 until user.reload.meetings_list_last_viewed_at&.>=(time)
    end
  end
end
