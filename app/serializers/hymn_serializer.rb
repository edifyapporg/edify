# One hymn from the hymnbook (Edify::Hymns), for GET /api/v1/hymns and the search_hymns MCP tool, with when the unit
# last sang it. See docs/api.md.
class HymnSerializer
  # @param hymns [Array<Edify::Hymns::Hymn>]
  # @param unit [Unit] the unit whose meetings say when each hymn was last sung
  # @return [Array<Hash>]
  def self.list(hymns, unit:)
    last_sung = ::Songs::LastSung.new(unit: unit, titles: hymns.map(&:song_title))
    hymns.map { |hymn| call(hymn, last_sung: last_sung[hymn.song_title]) }
  end

  # @param hymn [Edify::Hymns::Hymn]
  # @param last_sung [Date, nil] the unit's last meeting up to today that sang it (Songs::LastSung), or nil
  # @return [Hash]
  def self.call(hymn, last_sung:)
    {
      number: hymn.number,
      title: hymn.title,
      song_title: hymn.song_title,
      last_sung: last_sung,
    }
  end
end
