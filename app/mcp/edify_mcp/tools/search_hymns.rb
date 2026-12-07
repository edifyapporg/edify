module EdifyMcp
  module Tools
    # The MCP counterpart of GET /api/v1/hymns, answering with the same search and serializer.
    class SearchHymns < Tool
      Hymns = ::Edify::Hymns

      tool_name "search_hymns"
      title "Search the hymnbook"
      description <<~DESC.squish
        Looks up hymns in the hymnbook, in number order. A query of digits (such as 85 or #85) finds the hymn with
        that number; any other query finds hymns whose title contains every word of it, in any order, ignoring case
        and punctuation. A song title as Edify stores it, such as "Come, Follow Me #116" from get_meeting or
        list_recent_songs, finds that hymn. Leave the query out to list hymns from the start; the limit has no maximum,
        so a large one lists them all. Each result gives the hymn's number, its title, song_title, the title as Edify
        stores it (such as "How Firm a Foundation #85"), and last_sung, the date of the ward's last meeting up to today
        that sang it (not as prelude or postlude), or null if Edify has no record of it being sung. Use it to find or
        confirm a hymn's number before set_songs, since some titles have more than one number, or to choose hymns to
        suggest, favoring those not sung lately.
      DESC
      input_schema(
        properties: {
          query: {
            type: "string", minLength: Hymns::SEARCH_QUERY_LENGTH.min, maxLength: Hymns::SEARCH_QUERY_LENGTH.max,
            description: "A hymn number, or words from the hymn's title."
          },
          limit: {
            type: "integer", minimum: Hymns::SEARCH_MIN_LIMIT,
            description: "Most hymns to return. Default #{Hymns::SEARCH_DEFAULT_LIMIT}."
          },
        },
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:, query: nil, limit: Hymns::SEARCH_DEFAULT_LIMIT)
          log_call(server_context, { query: query, limit: limit })
          user = current_user(server_context)
          return not_authorized unless authorized?(user, :hymn, :index?)

          query = query&.squish
          return respond_with_error("The query needs at least one letter or digit besides spaces.") if query == ""

          respond_with(
            query: query,
            limit: limit,
            hymns: ::HymnSerializer.list(Hymns.search(query, limit: limit), unit: user.unit)
          )
        end
      end
    end
  end
end
