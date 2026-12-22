module EdifyMcp
  module Tools
    # Lists the speaker names on the ward's talks that link to no member, with Talks::UnmatchedSpeakers. It has no API
    # endpoint yet.
    class ListUnmatchedSpeakers < Tool
      UnmatchedSpeakers = ::Talks::UnmatchedSpeakers

      tool_name "list_unmatched_speakers"
      title "List unmatched speakers"
      description <<~DESC.squish
        Lists the speaker names on the ward's talks that match no member. A talk counts toward a member's speaking
        history only when its speaker name is the member's name exactly, as "Last, First", so names copied from old
        programs ("Bro. Smith", "Jenny Smith", a misspelling) leave members looking as if they had never spoken, and
        list_stale_speakers then suggests them wrongly. Each result gives the name as the talks record it, how many
        talks give it, the first and last meeting dates, and up to #{UnmatchedSpeakers::LIKELY_MEMBERS_LIMIT} names
        of members it may mean; names with the most talks come first. Some names are visitors, such as stake
        speakers, who rightly match no member. Go over the rest with the leader, and confirm with search_members
        before treating a likely member as the speaker. total_speakers and total_talks count every unmatched name and
        talk, beyond the limit. It needs a bishopric or clerk role.
      DESC
      input_schema(
        properties: {
          limit: {
            type: "integer", minimum: UnmatchedSpeakers::LIMIT_RANGE.min, maximum: UnmatchedSpeakers::LIMIT_RANGE.max,
            description: "Most names to return. Default #{UnmatchedSpeakers::DEFAULT_LIMIT}."
          },
        },
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, limit: UnmatchedSpeakers::DEFAULT_LIMIT)
          log_call(server_context, { limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, ::Talk, :index?)

          query = UnmatchedSpeakers.new(unit: user.unit, members: user.unit.visible_members_for(user), limit: limit)
          respond_with(
            limit: limit,
            total_speakers: query.total_speakers,
            total_talks: query.total_talks,
            speakers: query.call.map { |speaker| serialize(speaker) }
          )
        end

        private

        def serialize(speaker)
          speaker.to_h.merge(first_date: speaker.first_date.iso8601, last_date: speaker.last_date.iso8601)
        end
      end
    end
  end
end
