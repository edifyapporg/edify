class Meeting < ApplicationRecord
  CONTRIBUTOR_TITLES = {
    presider_name: "Presiding",
    conductor_name: "Conducting",
    chorister_name: "Chorister",
    organist_name: "Organist",
    opening_prayer_name: "Opening Prayer",
    closing_prayer_name: "Closing Prayer",
  }.freeze
  # Each contributor attribute by the name the API and MCP tools give it (presider for presider_name, and so on).
  CONTRIBUTOR_FIELDS = CONTRIBUTOR_TITLES.keys.index_by { it.to_s.delete_suffix("_name").to_sym }.freeze
  # The fewest talks a sacrament meeting needs to count as fully scheduled. Fewer than this and the meeting's
  # schedulers are notified that it still needs speakers.
  MINIMUM_SPEAKERS = 2
  # How many days a list of meetings covers when a client gives no end date, and the most one request may cover.
  # Shared by the API and the MCP tools.
  DEFAULT_LISTING_DAYS = 84
  MAX_LISTING_DAYS = 366

  # A talk takes its date and ward from its meeting, so a meeting with talks can't be destroyed.
  has_many :talks, -> { order(position: :asc) }, dependent: :restrict_with_error
  # Songs load in program order (see Song::PROGRAM_ORDER), then in the order they were added, including when
  # preloaded. Queries that reach songs through this association, such as Unit#songs, inherit that order, so one
  # wanting another order uses reorder.
  has_many :songs, -> { in_order_of(:song_type, ::Song::PROGRAM_ORDER, filter: false).order(:id) },
           dependent: :destroy
  belongs_to :unit
  belongs_to :scheduler, class_name: "User", optional: true

  include RefreshesMeetingPages

  has_noticed_notifications param_name: :meeting

  enum :meeting_type, {
    sacrament_meeting: 0,
    testimony_meeting: 1,
    ward_conference: 2,
    stake_conference: 3,
    general_conference: 4,
    primary_program: 5,
    musical_testimony: 6,
  }

  validates :meeting_type, :date, presence: true
  validates :date, uniqueness: { scope: :unit, message: I18n.t("models.meeting.date_not_unique") }, if: :date?

  strip_attributes

  scope :future, -> { occurring_after(Date.current) }
  scope :most_recent_first, -> { order(date: :desc) }
  scope :occurring_after, ->(date) { where("date > ?", date) }
  scope :occurring_on_or_after, ->(date) { where(date: date..) }
  scope :occurring_on_or_before, ->(date) { where(date: ..date) }
  scope :occurring_between, ->(from, to) { where(date: from..to) }
  scope :oldest_first, -> { order(date: :asc) }

  # The meetings in a list of them (GET /api/v1/meetings and the list_meetings MCP tool), earliest first, with what
  # MeetingSummarySerializer reads.
  # @param from [Date]
  # @param to [Date]
  def self.listed_between(from, to)
    occurring_between(from, to).order(:date).includes(:talks, :songs, :scheduler)
  end

  # Why a range of dates can't be listed, for the API and the MCP tool alike.
  # @param from [Date]
  # @param to [Date]
  # @return [String, nil]
  def self.listing_range_error(from, to)
    return "to must not be before from." if to < from

    "The range may span at most #{MAX_LISTING_DAYS} days." if (to - from) > MAX_LISTING_DAYS
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[date meeting_type]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[]
  end

  def not_fully_scheduled?
    status != :ok
  end

  def not_yet_occurred?
    date >= Date.current
  end

  # No one has been chosen to find speakers for a meeting that still needs them before it happens. A type that takes
  # no talks, such as a conference, never counts as not fully scheduled, so it never needs a scheduler.
  def needs_scheduler?
    scheduler_id.nil? && not_yet_occurred? && not_fully_scheduled?
  end

  def status
    case meeting_type.to_sym
    when :sacrament_meeting, :ward_conference
      sacrament_status
    else
      :ok
    end
  end

  def sacrament_status
    if talk_count.zero?
      :empty
    elsif talk_count < MINIMUM_SPEAKERS
      :incomplete
    else
      :ok
    end
  end

  def talk_count
    @talk_count ||= talks.size
  end

  def unit_members
    @unit_members ||= unit.members
  end
end
