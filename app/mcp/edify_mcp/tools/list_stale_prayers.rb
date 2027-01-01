module EdifyMcp
  module Tools
    # Lists the members who haven't prayed in sacrament meeting lately, with Members::StalePrayers. It has no API
    # endpoint yet.
    class ListStalePrayers < Tool
      StalePrayers = ::Members::StalePrayers
      StaleSpeakers = ::Members::StaleSpeakers

      tool_name "list_stale_prayers"
      title "List who hasn't prayed lately"
      description <<~DESC.squish
        Lists ward members ordered by how long since they last gave an opening or closing prayer in sacrament meeting:
        those with no prayer on record first, then the longest since their last. Members already down for an upcoming
        prayer are left out, and so are Primary children unless group includes primary. Each result gives the member's name, gender, age group, band (as list_stale_speakers
        gives them) and last_prayer_date (null if none is on record). Nothing is known of prayers before
        on_record_since, so don't say a member has never prayed. paused_until is the last day of a pause on the
        member's speaking invitations, or null; if it is set, mention it before suggesting the member. Prayers are
        typed names, counted for a member only when the name clearly means that one. unmatched lists up to
        #{StalePrayers::UNMATCHED_LIMIT} recent names that fit no member, or several: before suggesting someone listed
        here with a similar name, ask the leader whether they are the same person. Some are visitors. Use it to suggest
        who to ask to pray, such as "a young woman who hasn't prayed this year", and update_meeting to record who
        will, with the name as given here. It needs a bishopric or clerk role.
      DESC
      input_schema(
        properties: {
          months: {
            type: "integer", minimum: StalePrayers::MONTHS_RANGE.min, maximum: StalePrayers::MONTHS_RANGE.max,
            description: "Members who have not prayed in at least this many months. Default #{StalePrayers::DEFAULT_MONTHS}."
          },
          limit: {
            type: "integer", minimum: StalePrayers::LIMIT_RANGE.min, maximum: StalePrayers::LIMIT_RANGE.max,
            description: "Most members to return. Default #{StalePrayers::DEFAULT_LIMIT}."
          },
          group: {
            type: "string",
            description: "Only these members: #{StaleSpeakers::GROUP_HELP}. Primary is children 8-11. Youth are 12 " \
                         "until June 1 of the year they turn 18. Default " \
                         "#{StalePrayers::DEFAULT_GROUP}, which leaves out Primary children; " \
                         "include primary only if the leader asks for children."
          },
          gender: {
            type: "string", enum: StaleSpeakers::GENDERS,
            description: "Only members of this gender, combined with group. Omit for both."
          },
        },
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, months: StalePrayers::DEFAULT_MONTHS, limit: StalePrayers::DEFAULT_LIMIT,
                 group: StalePrayers::DEFAULT_GROUP, gender: nil)
          log_call(server_context, { months: months, limit: limit, group: group, gender: gender })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Member, :index?)
          unless StaleSpeakers.valid_group?(group)
            return respond_with_error("group must be #{StaleSpeakers::GROUP_HELP}.")
          end

          query = StalePrayers.new(unit: user.unit, members: user.unit.visible_members_for(user), months: months,
                                   limit: limit, group: group, gender: gender)
          respond_with(
            months: months,
            group: group,
            gender: gender,
            prayed_before: query.prayed_before,
            on_record_since: query.on_record_since,
            members: query.call.map { ::StalePrayerSerializer.call(it) },
            unmatched: query.unmatched.map(&:to_h)
          )
        end
      end
    end
  end
end
