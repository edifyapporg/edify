module LinkHelper
  def button_to_access_request_reject(access_request, options = {})
    button_to "Reject", reject_access_request_path(access_request),
              method: :put,
              disabled: access_request.rejected?,
              class: ["btn btn-outline-danger btn-sm", options[:class]].compact.join(" "),
              title: "Reject this request",
              data: { "bs-toggle" => "tooltip" },
              form: { class: "d-inline",
                      data: { turbo_confirm: "Reject #{access_request.user.name} from access to your ward?" } }
  end

  # Turbo submits the form, and each destroy action answers with a turbo stream that removes the record from the page.
  def button_to_delete(resource_or_array, options = {})
    url = polymorphic_path(resource_or_array)
    resource = if resource_or_array.is_a?(Array)
                 resource_or_array.last
               else
                 resource_or_array
               end

    resource_name = resource.class.name.underscore.humanize(capitalize: false)
    form_data = { turbo_confirm: "Delete this #{resource_name}?", turbo_frame: options[:turbo_frame] }.compact
    button_to url,
              method: :delete,
              class: ["btn btn-outline-danger btn-sm", options[:class]].compact.join(" "),
              title: "Delete #{resource_name}",
              data: { "bs-toggle" => "tooltip" },
              form: { class: "d-inline", data: form_data } do
      fa_icon("trash")
    end
  end

  def link_to_edit(resource_or_array, options = {})
    html_class = options.delete(:class)
    url = edit_polymorphic_path(resource_or_array)
    resource = if resource_or_array.is_a?(Array)
                 resource_or_array.last
               else
                 resource_or_array
               end

    resource_name = resource.class.name.underscore.humanize(capitalize: false)
    default_options = {
      class: ["btn btn-outline-primary btn-sm", html_class].compact.join(" "),
      title: "Edit #{resource_name}",
      data: {
        "bs-toggle" => "tooltip",
      },
    }
    link_to fa_icon("pencil-alt"), url, default_options.merge(options)
  end

  def button_to_meeting_delete(meeting, options = {})
    button_to_delete(meeting, options)
  end

  def link_to_meeting_edit(meeting, options = {})
    link_to_edit(meeting, options)
  end

  # The member card sits in a Turbo frame. Deleting from the member's own page redirects to the members list, which has
  # to replace the whole page rather than the frame.
  def button_to_member_delete(member, options = {})
    button_to_delete(member, options.merge(turbo_frame: "_top"))
  end

  def link_to_member_edit(member, options = {})
    link_to_edit(member, options)
  end

  def button_to_note_delete(note, options = {})
    button_to_delete([note.member, note], options)
  end

  def link_to_note_edit(note, options = {})
    link_to_edit([note.member, note], options)
  end

  def link_to_program_member_edit(meeting, options = {})
    link_to_edit([:contributors, meeting], options)
  end

  def button_to_song_delete(song, options = {})
    button_to_delete([song.meeting, song], options)
  end

  def link_to_song_edit(song, options = {})
    link_to_edit([song.meeting, song], options)
  end

  def button_to_talk_delete(talk, options = {})
    button_to_delete([talk.meeting, talk], options)
  end

  def link_to_talk_edit(talk, options = {})
    link_to_edit([talk.meeting, talk], options)
  end

  def button_to_user_delete(user, options = {})
    button_to_delete(user, options)
  end

  def link_to_user_edit(user, options = {})
    link_to_edit(user, options)
  end
end
