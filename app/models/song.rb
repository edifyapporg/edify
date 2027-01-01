class Song < ApplicationRecord
  # Saving a song touches its meeting, so the meetings list sees it as changed.
  belongs_to :meeting, touch: true
  has_one :unit, through: :meeting

  include RefreshesMeetingPages

  # The history of changes to a song, kept after it is deleted (see Meeting).
  has_paper_trail on: %i[create update destroy]

  enum :song_type, {
    opening_hymn: 0,
    sacrament_hymn: 1,
    congregational_hymn: 2,
    musical_number: 3,
    closing_hymn: 4,
    prelude: 5,
    postlude: 6,
  }

  # The order of song types in a sacrament meeting's program, which Meeting#songs loads them in. The enum's stored
  # numbers predate it (prelude is 5), so sorting by song_type would list the prelude after the closing hymn.
  PROGRAM_ORDER = %w[
    prelude opening_hymn sacrament_hymn congregational_hymn musical_number closing_hymn postlude
  ].freeze

  # The types the congregation sings, which are almost always a hymn from the hymnbook as printed. A musical number,
  # prelude or postlude is often an arrangement, so a hymn's title there isn't necessarily that hymn.
  CONGREGATIONAL_TYPES = %w[opening_hymn sacrament_hymn congregational_hymn closing_hymn].freeze

  validates :song_type, :title, presence: true

  # Sorts songs in program order, and within a type in the order they were added, as Meeting#songs loads them. It sorts
  # in memory, for a write's preview: songs built but not yet saved are added to the end of the loaded list, and here
  # come last within their type instead.
  # @param songs [Enumerable<Song>]
  # @return [Array<Song>]
  def self.in_program_order(songs)
    songs.sort_by { [PROGRAM_ORDER.index(it.song_type), it.id || ::Float::INFINITY] }
  end

  # @return [ActiveSupport::Duration, nil]
  def duration_since_previously_sung
    previous_song = unit.song_last_sung(title, meeting_date)

    (meeting_date - previous_song.meeting_date).to_i.days if previous_song.present?
  end

  def meeting_date
    meeting.date
  end
end
