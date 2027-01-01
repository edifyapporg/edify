class Talk < ApplicationRecord
  # Limits on listing talks, shared by the API and the MCP tools.
  LISTING_DEFAULT_LIMIT = 50
  LISTING_LIMIT_RANGE = (1..200)
  FILTER_TEXT_LENGTH = (2..100)

  DEFAULT_PURPOSE_LIST = [
    "Calling Change",
    "Departing College Student",
    "Departing Missionary",
    "New Ward Member",
    "Returning Missionary",
    "Stake Representative",
    "Ward Conference",
    "Youth Speaker",
  ].freeze

  # Saving a talk touches its meeting, and moving one touches both meetings, so the meetings list sees them as changed.
  belongs_to :meeting, touch: true
  belongs_to :member, optional: true
  has_one :unit, through: :meeting
  # Moving a talk leaves alone the updated_at of the talks that shift around it, so only the talk moved flashes on the
  # meeting's page (MeetingsHelper#row_flash_data).
  acts_as_list scope: :meeting, touch_on_update: false

  include RefreshesMeetingPages

  # The history of changes to a talk, kept after it is deleted (see Meeting). A talk placed or moved is recorded, but
  # not the ones that shift to make room, nor linking talks to members in bulk: neither saves the talks one by one.
  has_paper_trail on: %i[create update destroy]

  validates :speaker_name, presence: true
  # Only as a talk is placed on a meeting, so one already on a general conference can still be changed.
  validate :meeting_accepts_talks, if: -> { new_record? || meeting_id_changed? }

  strip_attributes

  # Talks by their meeting's date, in program order within a meeting, then by id, so the order is the same on every
  # load: the Talks page (whose date sort calls these by name, through Ransack) and a member's page.
  scope :sort_by_meeting_date_asc, -> { joins(:meeting).order(::Meeting.arel_table[:date].asc, *program_order) }
  scope :sort_by_meeting_date_desc, -> { joins(:meeting).order(::Meeting.arel_table[:date].desc, *program_order) }
  # Talks whose speaker name contains every word of the query (see ApplicationRecord.matching_every_word).
  scope :speaker_matching, ->(query) { matching_every_word(:speaker_name, query) }
  # Talks whose purpose contains the text, ignoring case: "missionary" finds "Departing Missionary".
  scope :purpose_containing, lambda { |text|
    where(arel_table[:purpose].matches("%#{sanitize_sql_like(text.to_s.squish)}%", nil, false))
  }

  # Talks narrowed by any of these filters, newest meeting first and in program order within a meeting, with their
  # meetings loaded. Shared by the API's talks list and the list_talks MCP tool; call it on a unit's talks.
  # @param speaker [String, nil] every word must appear in the speaker name
  # @param purpose [String, nil] contained in the purpose, ignoring case
  # @param from [Date, nil] first meeting date, inclusive
  # @param to [Date, nil] last meeting date, inclusive
  # @return [ActiveRecord::Relation]
  def self.filtered(speaker: nil, purpose: nil, from: nil, to: nil)
    relation = unscope(:order).includes(:meeting)
    relation = relation.speaker_matching(speaker) if speaker
    relation = relation.purpose_containing(purpose) if purpose
    relation = relation.where(meetings: { date: from.. }) if from
    relation = relation.where(meetings: { date: ..to }) if to
    relation.reorder(::Meeting.arel_table[:date].desc, arel_table[:position].asc)
  end

  # @return [Array<Arel::Nodes::Ordering>] a meeting's talks in program order, with the id settling any tie
  def self.program_order
    [arel_table[:position].asc, arel_table[:id].asc]
  end

  before_save :match_member

  delegate :date, :date?, to: :meeting, allow_nil: true

  def self.ransackable_attributes(_auth_object = nil)
    %w[purpose speaker_name topic member_id]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[]
  end

  # @return [ActiveSupport::Duration, nil]
  def duration_since_previously_spoke
    previous_talk = unit.speaker_last_talk(speaker_name, meeting_date)

    (meeting_date - previous_talk.meeting_date).to_i.days if previous_talk.present?
  end

  def meeting_date
    meeting.date
  end

  def member_name
    member&.name
  end

  def topic_truncated
    return if topic.blank?
    return topic if topic.length <= 50

    "#{topic.first(50)}..."
  end

  def unit_members
    meeting.unit.members
  end

  private

  # Ward members don't speak in general conference, so a talk there is a mistake. Every other type accepts talks.
  def meeting_accepts_talks
    errors.add(:base, :general_conference) if meeting&.general_conference?
  end

  # Links the talk to the member of its speaker's name. Where several members share the name, it links to the one
  # still in the ward, as Member.namesake_match decides, or to no one when that can't be told.
  def match_member
    return if meeting.nil?

    namesakes = unit_members.where(name: speaker_name)
    self.member_id = Member.namesake_match(namesakes, meeting.unit.last_synced_on)&.id
  end
end
