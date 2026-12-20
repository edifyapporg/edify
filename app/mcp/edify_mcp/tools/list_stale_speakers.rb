module EdifyMcp
  module Tools
    # The MCP counterpart of GET /api/v1/speakers/stale, answering with the same query and the same fields.
    class ListStaleSpeakers < Tool
      StaleSpeakers = ::Members::StaleSpeakers

      tool_name "list_stale_speakers"
      title "List stale speakers"
      description <<~DESC.squish
        Lists ward members ordered by how long since they last spoke in sacrament meeting: those who have never
        spoken first, then the longest since their last talk. Members already scheduled to speak and members whose
        invitations are paused are left out. Each result gives the member's name, gender, age group (primary, youth
        or adult), band and last talk date (null if never). A band is finer than an age group: a young men's quorum
        (deacons, teachers, priests), a young women's class (builders_of_faith, messengers_of_hope,
        gatherers_of_light), young_adults_18_24 or young_adults_25_29, or a decade from 30s up, such as 70s for a
        member in their seventies. Use it to suggest who to invite to speak, such as "a deacon and a Gatherer who
        haven't spoken this year" or "a sister in her 70s" (group 70s, gender female).
      DESC
      input_schema(
        properties: {
          months: {
            type: "integer", minimum: StaleSpeakers::MONTHS_RANGE.min, maximum: StaleSpeakers::MONTHS_RANGE.max,
            description: "Members who have not spoken in at least this many months. Default #{StaleSpeakers::DEFAULT_MONTHS}."
          },
          limit: {
            type: "integer", minimum: StaleSpeakers::LIMIT_RANGE.min, maximum: StaleSpeakers::LIMIT_RANGE.max,
            description: "Most members to return. Default #{StaleSpeakers::DEFAULT_LIMIT}."
          },
          group: {
            type: "string",
            description: "Only these members: #{StaleSpeakers::GROUP_HELP}. Primary is children 8-11. Youth are 12 " \
                         "until June 1 of the year they turn 18. Omit for everyone."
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
        def call(server_context:, months: StaleSpeakers::DEFAULT_MONTHS, limit: StaleSpeakers::DEFAULT_LIMIT,
                 group: nil, gender: nil)
          log_call(server_context, { months: months, limit: limit, group: group, gender: gender })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, :speaker, :stale?)
          unless group.nil? || StaleSpeakers.valid_group?(group)
            return respond_with_error("group must be #{StaleSpeakers::GROUP_HELP}.")
          end

          query = StaleSpeakers.new(members: user.unit.visible_members_for(user), months: months, limit: limit,
                                    group: group, gender: gender)
          respond_with(
            months: months,
            group: group,
            gender: gender,
            spoken_before: query.spoken_before,
            speakers: query.call.map { |member| ::StaleSpeakerSerializer.call(member) }
          )
        end
      end
    end
  end
end
