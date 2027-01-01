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
  # The types whose speakers the ward plans, and which count as not fully scheduled until they have MINIMUM_SPEAKERS.
  TYPES_WITH_TALKS = %w[sacrament_meeting ward_conference].freeze
  # The types the stake or the Church plans. The ward has nothing to plan for them, so they have no progress,
  # but it can record its own speakers and the hymns at a stake conference.
  TYPES_PLANNED_ELSEWHERE = %w[stake_conference general_conference].freeze
  # The songs a meeting's music needs. The musical number, congregational hymn, prelude and postlude are optional.
  REQUIRED_SONG_TYPES = %w[opening_hymn sacrament_hymn closing_hymn].freeze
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

  # The history of changes to a meeting, kept after it is deleted. PaperTrail also records `touch` unless told which
  # events to record, and saving a talk or song touches its meeting. Each request says who is making its changes, and
  # how: see ApplicationController, Api::V1::BaseController and EdifyMcp::Tool.
  has_paper_trail on: %i[create update destroy]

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
  # A meeting already of this type with talks can still be changed in other ways.
  validate :no_talks_on_general_conference, on: :update, if: :meeting_type_changed?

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
    takes_talks? ? sacrament_status : :ok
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

  def takes_talks?
    meeting_type.in?(TYPES_WITH_TALKS)
  end

  # False for a conference, which the stake or the Church plans.
  def planned_by_ward?
    !meeting_type.in?(TYPES_PLANNED_ELSEWHERE)
  end

  # Whether the ward still has planning to do: it plans the meeting, and the meeting hasn't happened yet. Progress on a
  # meeting that is already over is no longer worth flagging.
  def still_to_plan?
    planned_by_ward? && not_yet_occurred?
  end

  # Done when the meeting has a scheduler, and needs attention when it needs one (see #needs_scheduler?). Nil when
  # there is nothing to show: a conference, or a meeting with no scheduler that doesn't need one.
  # @return [Meeting::Progress, nil]
  def scheduler_progress
    return unless planned_by_ward?

    if scheduler_id
      Progress.done
    elsif needs_scheduler?
      Progress.needs_attention
    end
  end

  # The talks counted against MINIMUM_SPEAKERS, the same rule as #status. Not applicable to a type that takes no talks,
  # and nil for a conference.
  # @return [Meeting::Progress, nil]
  def talks_progress
    return unless planned_by_ward?
    return Progress.not_applicable unless takes_talks?

    Progress.counted(talk_count, MINIMUM_SPEAKERS)
  end

  # The REQUIRED_SONG_TYPES the meeting has, out of all of them. Nil for a conference. Reads the loaded songs, so a list
  # of meetings can preload them.
  # @return [Meeting::Progress, nil]
  def music_progress
    return unless planned_by_ward?

    present_types = songs.map(&:song_type)
    Progress.counted(REQUIRED_SONG_TYPES.count { it.in?(present_types) }, REQUIRED_SONG_TYPES.size)
  end

  # The contributors (CONTRIBUTOR_TITLES) that are filled in, out of all of them. Nil for a conference.
  # @return [Meeting::Progress, nil]
  def contributors_progress
    return unless planned_by_ward?

    Progress.counted(CONTRIBUTOR_TITLES.keys.count { self[it].present? }, CONTRIBUTOR_TITLES.size)
  end

  # When each contributor changed, for those who changed in the last minute, so the meeting's page can flash them. Talks
  # and songs have their own updated_at; contributors are the meeting's columns, so their times come from its history.
  # @return [Hash{Symbol => ActiveSupport::TimeWithZone}] by contributor attribute, such as :presider_name
  def contributors_changed_at
    recent = versions.where(created_at: 1.minute.ago..).order(:id)
    recent.each_with_object({}) do |version, times|
      changed = CONTRIBUTOR_TITLES.keys & version.object_changes.to_h.keys.map(&:to_sym)
      changed.each { times[it] = version.created_at }
    end
  end

  # The unit's meeting just before this one by date, or nil when this is its first.
  # @return [Meeting, nil]
  def previous_meeting
    unit.meetings.where(date: ...date).order(date: :desc).first
  end

  # The unit's meeting just after this one by date, or nil when this is its last.
  # @return [Meeting, nil]
  def next_meeting
    unit.meetings.occurring_after(date).order(:date).first
  end

  def talk_count
    @talk_count ||= talks.size
  end

  def unit_members
    @unit_members ||= unit.members
  end

  private

  # A general conference takes no talks (see Talk), and its page doesn't show any, so a meeting with talks can't become
  # one until they are moved or deleted.
  def no_talks_on_general_conference
    errors.add(:base, :general_conference_with_talks) if general_conference? && talks.any?
  end
end
