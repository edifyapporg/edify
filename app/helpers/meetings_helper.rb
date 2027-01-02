module MeetingsHelper
  # How recent a change to a meeting must be for the meetings list to flash it, so a return after a long while doesn't
  # flash everything changed since.
  CHANGES_FLASHED_FOR = 5.minutes

  # The data for a meeting's row on the meetings list to flash itself (highlight_controller): when the meeting last
  # changed, by anyone, as saving a talk or song touches it; when the viewer last viewed the list; and how recent a
  # change must be. The row decides, so a row that a live refresh morphs flashes when its meeting changes. Times are
  # fractional seconds, so a change in the same second as the last view still counts.
  #
  # @param meeting [Meeting]
  # @param last_viewed_at [ActiveSupport::TimeWithZone]
  # @return [Hash]
  def meeting_flash_data(meeting, last_viewed_at)
    { controller: "highlight", highlight_created_value: meeting.updated_at.to_f,
      highlight_since_value: last_viewed_at.to_f, highlight_window_value: CHANGES_FLASHED_FOR.to_i }
  end

  # The data for a song's, talk's or contributor's row on a meeting's page to flash itself when it was added or changed
  # in the last few seconds (highlight_controller), whoever changed it.
  #
  # @param changed_at [ActiveSupport::TimeWithZone, nil] nil for a row that hasn't changed lately
  # @return [Hash]
  def row_flash_data(changed_at)
    { controller: "highlight", highlight_created_value: changed_at&.to_f }
  end

  # Makes the page refresh itself when one of the unit's meetings, talks or songs changes, from any browser, the API or
  # MCP. A refresh is not a browser reload: it morphs the open page to match a fresh copy (see RefreshesMeetingPages).
  # scroll: :preserve stops Turbo from scrolling back to the top afterwards. The page also refreshes when a dropped
  # connection comes back, for the changes it missed (reconnect_refresh_controller), and after a load during which a
  # refresh came, which Turbo drops (dropped_refresh_controller).
  def listen_for_meeting_changes
    turbo_refreshes_with(method: :morph, scroll: :preserve)
    tag.div(turbo_stream_from(*::RefreshesMeetingPages.stream_for(current_unit)),
            hidden: true,
            data: { controller: "reconnect-refresh dropped-refresh",
                    action: "turbo:before-stream-render@document->dropped-refresh#remember " \
                            "turbo:before-fetch-request@document->dropped-refresh#settle " \
                            "turbo:load@document->dropped-refresh#askAgain" })
  end

  # A meeting's date as the meetings list shows it, with only what sets it apart: the weekday when it isn't a Sunday,
  # as nearly every meeting is on one, and the year when it isn't the current year.
  #
  #   short_meeting_date(Date.new(2027, 1, 3))   # => "3 Jan", in 2027
  #   short_meeting_date(Date.new(2026, 12, 25)) # => "Fri 25 Dec 2026", in 2027
  #
  # @param date [Date]
  # @return [String]
  def short_meeting_date(date)
    format = if date.year == ::Date.current.year
               date.sunday? ? :day_and_month : :weekday_day_and_month
             else
               date.sunday? ? :day_month_and_year : :weekday_day_month_and_year
             end
    l(date, format: format)
  end

  # A speaker's name as the meetings list shows it: a membership record's "Last, First" as "First L.", and a name typed
  # any other way, such as "Sister Jones", as typed. Two speakers with the same short name aren't told apart; their full
  # names are on the meeting's page.
  #
  #   short_speaker_name("Smith, Jane")  # => "Jane S."
  #   short_speaker_name("Sister Jones") # => "Sister Jones"
  #
  # @param name [String]
  # @return [String]
  def short_speaker_name(name)
    parts = name.to_s.split(",").map(&:strip).compact_blank
    return name.to_s.strip if parts.size < 2

    "#{parts.last} #{parts.first[0]}."
  end

  def badge_for_meeting_type(meeting_type)
    text = meeting_badge_attributes.dig(meeting_type, :text)
    color = meeting_badge_attributes.dig(meeting_type, :color)

    content_tag(
      :span,
      text,
      class: ["badge", "bg-#{color}"].join(" "),
      data: { "bs-toggle" => "tooltip" },
      title: meeting_type.titleize
    )
  end

  def meeting_badge_attributes
    {
      sacrament_meeting: { text: "SM", color: "success" },
      testimony_meeting: { text: "TM", color: "secondary" },
      ward_conference: { text: "WC", color: "success" },
      stake_conference: { text: "SC", color: "info" },
      general_conference: { text: "GC", color: "primary" },
      primary_program: { text: "PP", color: "info" },
      musical_testimony: { text: "MT", color: "secondary" }
    }.with_indifferent_access.freeze
  end

  def select_options_for_meeting_scheduler(meeting)
    users = current_unit.users.where.not(id: current_user.id).to_a
    users.unshift(current_user)
    select_array = users.map { |user| [user.name, user.id] }
    select_array.push(["Unassigned", ""])
    bishopric_user_id = current_user.bishopric? ? current_user.id : nil
    new_meeting_default = (meeting.scheduler_id || bishopric_user_id).to_s
    default_value = meeting.persisted? ? meeting.scheduler_id.to_s : new_meeting_default

    options_for_select(select_array, default_value)
  end
end
