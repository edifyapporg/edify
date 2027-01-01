module DropdownHelper
  def build_dropdown_menu(title, items, options = {})
    container_tag = :div
    container_class = "btn-group"
    label = options.delete(:label)

    content_tag container_tag, class: [container_class, options[:class]].join(" ") do
      toggle_tag = :button
      toggle_class = "btn btn-outline-secondary dropdown-toggle"
      concat content_tag(toggle_tag, class: toggle_class, data: { "bs-toggle" => "dropdown" }) {
        safe_concat title
        safe_concat "&nbsp;"
      }

      concat content_tag(:div, class: "dropdown-menu") {
        items.reject { |item| item[:visible] == false }.each do |item|
          if item[:role] == :separator
            concat content_tag(:div, "", class: "dropdown-divider")
          else
            active = item[:active] ? "active" : nil
            disabled = item[:disabled] ? "disabled" : nil
            html_class = ["dropdown-item", active, disabled, item[:class]].compact.join(" ")
            concat link_to item[:name], item[:link], { class: html_class }.merge(item.slice(:method, :data))
          end
        end
      }
      concat content_tag(:span, label_tag(label), class: "dropdown-label") if label.present?
    end
  end

  def filter_meetings_type_dropdown(request_params, options = {})
    existing_meeting_type_filter = request_params.dig(:q, :meeting_type_eq).presence&.to_i

    title = if existing_meeting_type_filter.nil?
              "All types"
            elsif existing_meeting_type_filter.in?(Meeting.meeting_types.values)
              Meeting.meeting_types.invert[existing_meeting_type_filter].humanize
            else
              "Unknown filter"
            end

    dropdown_items = [
      { name: "Show all",
        link: request_params.deep_merge(q: { meeting_type_eq: nil }),
        active: existing_meeting_type_filter.nil? },
    ]

    Meeting.meeting_types.each do |name, value|
      dropdown_items << {
        name: name.humanize,
        link: request_params.deep_merge(q: { meeting_type_eq: value }),
        active: existing_meeting_type_filter == value
      }
    end

    build_dropdown_menu(title, dropdown_items, options)
  end

  def filter_members_gender_dropdown(request_params, options = {})
    existing_gender_filter = request_params.dig(:q, :gender_eq).presence

    title = case existing_gender_filter
            when nil
              "Combined"
            when "0"
              "Male"
            when "1"
              "Female"
            else
              "Unknown filter"
            end

    dropdown_items = [
      { name: "Combined",
        link: request_params.deep_merge(q: { gender_eq: nil }),
        active: existing_gender_filter.nil? },
      { name: "Male",
        link: request_params.deep_merge(q: { gender_eq: "0" }),
        active: existing_gender_filter == "0" },
      { name: "Female",
        link: request_params.deep_merge(q: { gender_eq: "1" }),
        active: existing_gender_filter == "1" },
    ]

    build_dropdown_menu(title, dropdown_items, options)
  end

  def filter_members_age_dropdown(request_params, options = {})
    adult_threshold = Member.earliest_youth_birth_year.to_s
    youth_threshold = Member.earliest_child_birth_year.to_s

    all_ages_filter = { birth_year_gteq: nil, birth_year_lt: nil }
    adult_filter = { birth_year_gteq: nil, birth_year_lt: adult_threshold }
    youth_filter = { birth_year_gteq: adult_threshold, birth_year_lt: youth_threshold }
    child_filter = { birth_year_gteq: youth_threshold, birth_year_lt: nil }

    existing_age_filter = [:birth_year_gteq, :birth_year_lt].index_with do |attr|
      request_params.dig(:q, attr).presence
    end

    title = case existing_age_filter
            when all_ages_filter then "All ages"
            when adult_filter then "Adults"
            when youth_filter then "Youth"
            when child_filter then "Children"
            else "Custom ages"
            end

    dropdown_items = [
      { name: "All", link: request_params.deep_merge(q: all_ages_filter),
        active: existing_age_filter == all_ages_filter },
      { name: "Adults", link: request_params.deep_merge(q: adult_filter),
        active: existing_age_filter == adult_filter },
      { name: "Youth", link: request_params.deep_merge(q: youth_filter),
        active: existing_age_filter == youth_filter },
      { name: "Children", link: request_params.deep_merge(q: child_filter),
        active: existing_age_filter == child_filter },
    ]

    build_dropdown_menu(title, dropdown_items, options)
  end

  def filter_members_status_dropdown(request_params, options = {})
    existing_status_filter = request_params.dig(:q, :newcomers).presence

    title = case existing_status_filter
            when nil
              "Any status"
            when "true"
              "New members"
            else
              "Unknown filter"
            end

    dropdown_items = [
      { name: "Any status",
        link: request_params.deep_merge(q: { newcomers: nil }),
        active: existing_status_filter.nil? },
      { name: "New members",
        link: request_params.deep_merge(q: { newcomers: true }),
        active: existing_status_filter == "true" },
    ]

    build_dropdown_menu(title, dropdown_items, options)
  end

  def filter_talks_matched_dropdown(request_params, options = {})
    existing_matched_filter = request_params.dig(:q, :member_id_null).presence

    title = case existing_matched_filter
            when nil
              "All talks"
            when "false"
              "Matched"
            when "true"
              "Unmatched"
            else
              "Custom filter"
            end

    dropdown_items = [
      { name: "All",
        link: request_params.deep_merge(q: { member_id_null: nil }),
        active: existing_matched_filter.nil? },
      { name: "Matched",
        link: request_params.deep_merge(q: { member_id_null: false }),
        active: existing_matched_filter == "false" },
      { name: "Unmatched",
        link: request_params.deep_merge(q: { member_id_null: true }),
        active: existing_matched_filter == "true" },
    ]

    build_dropdown_menu(title, dropdown_items, options)
  end

  def meeting_view_dropdown(options = {})
    music = controller_name == "meetings" && action_name == "music"
    title = music ? "Music" : "Summary"

    dropdown_items = [
      {
        name: "Summary",
        link: meetings_path,
        active: !music,
      },
      {
        name: "Music",
        link: music_meetings_path,
        active: music,
      },
    ]

    build_dropdown_menu(title, dropdown_items, options)
  end

  def sort_members_dropdown(request_params, ransack_query, options = {})
    existing_sort_attribute = applied_sort_name(ransack_query)
    title = case existing_sort_attribute
            when "name"
              "By name"
            when "birth_year"
              "By age"
            when "current_paused_until"
              "By last talk"
            else
              "By custom sort"
            end

    dropdown_items = [
      { name: "Name",
        link: request_params.deep_merge(q: { s: "name asc" }),
        active: existing_sort_attribute == "name" },
      { name: "Age",
        link: request_params.deep_merge(q: { s: "birth_year desc" }),
        active: existing_sort_attribute == "birth_year" },
      { name: "Last talk",
        link: request_params.deep_merge(q: { s: Member::LAST_TALK_SORTS }),
        active: existing_sort_attribute == "current_paused_until" },
    ]

    build_dropdown_menu(title, dropdown_items, options)
  end

  def sort_talks_dropdown(ransack_query, options = {})
    existing_sort_attribute = applied_sort_name(ransack_query) || "meeting_date"
    title = case existing_sort_attribute
            when "speaker_name"
              "By name"
            when "meeting_date"
              "By date"
            else
              "By custom sort"
            end

    dropdown_items = [
      { name: "Date",
        link: sort_url(ransack_query, :meeting_date, default_order: :desc),
        active: existing_sort_attribute == "meeting_date" },
      { name: "Name",
        link: sort_url(ransack_query, :speaker_name, default_order: :asc),
        active: existing_sort_attribute == "speaker_name" },
    ]

    build_dropdown_menu(title, dropdown_items, options)
  end

  private

  # The name of the first sort Ransack will apply. The search's sorts also hold any that Ransack drops when it builds
  # the query, so the first one requested may not be the one the list is sorted by. A sort applies if it names a
  # sortable attribute or a sort_by_<name>_<dir> scope, the same rule Ransack uses.
  # @return [String, nil]
  def applied_sort_name(ransack_query)
    applied_sort = ransack_query.sorts.find do |sort|
      sort.valid? || ransack_query.object.respond_to?(:"sort_by_#{sort.name}_#{sort.dir}")
    end
    applied_sort&.name
  end
end
