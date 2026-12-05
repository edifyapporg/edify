# One hymn from the hymnbook (Edify::Hymns), for GET /api/v1/hymns and the search_hymns MCP tool. See docs/api.md.
class HymnSerializer
  # @param hymn [Edify::Hymns::Hymn]
  # @return [Hash]
  def self.call(hymn)
    {
      number: hymn.number,
      title: hymn.title,
      song_title: hymn.song_title,
    }
  end
end
