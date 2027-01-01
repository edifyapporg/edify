class Unit < ApplicationRecord
  has_many :access_requests, dependent: nil
  has_many :households, dependent: :destroy
  has_many :import_jobs, dependent: :destroy
  has_many :meetings, dependent: nil
  has_many :members, dependent: nil
  has_many :users, dependent: nil
  has_many :songs, through: :meetings
  has_many :talks, through: :meetings

  validates :name, presence: true
  validates :name, length: { minimum: 4 }, if: :name?

  # The ward a person means by a typed name, ignoring capitals and extra spaces. When several match, one with exactly
  # that name comes first, then the oldest.
  # @param name [String, nil]
  # @return [Unit, nil]
  def self.find_by_typed_name(name)
    typed = name.to_s.squish
    matches = where("lower(trim(regexp_replace(name, '\\s+', ' ', 'g'))) = lower(?)", typed).order(:id)
    matches.find { it.name == typed } || matches.first
  end

  # The history of changes to the ward's meetings, talks and songs, including those since deleted. Talks and songs are
  # found by their meeting, which may itself be deleted, or be older than the history and so known only from its row.
  # @return [ActiveRecord::Relation<PaperTrail::Version>]
  def history
    versions = ::PaperTrail::Version
    of_meetings = versions.where(item_type: "Meeting").where("#{recorded_id_sql('unit_id')} = ?", id)
    of_programs = versions.where(item_type: %w[Talk Song])
    in_meetings = ->(ids) { of_programs.where("#{recorded_id_sql('meeting_id')} IN (?)", ids) }

    of_meetings.or(in_meetings.call(meetings.select(:id))).or(in_meetings.call(of_meetings.select(:item_id)))
  end

  # @return [Integer]
  def meeting_count
    meetings.count
  end

  # @return [Integer]
  def member_count
    members.count
  end

  # @return [ActiveSupport::Duration]
  def next_available_sunday
    future_meeting_dates = meetings.future.order(:date).pluck(:date).select(&:sunday?).to_set

    proposed_date = Date.current.next_occurring(:sunday)
    proposed_date += 7.days while proposed_date.in?(future_meeting_dates)

    proposed_date
  end

  # @param [String] title
  # @param [Date] date
  # @return [Song, nil]
  def song_last_sung(title, date)
    return unless title.present? && date.present?

    songs.where("songs.title ilike ?", title)
         .where(meetings: { date: ...date })
         .where.not(song_type: [:prelude, :postlude])
         .reorder("meetings.date desc")
         .first
  end

  # @param [String] name
  # @param [Date] date
  # @return [Talk, nil]
  def speaker_last_talk(name, date)
    return unless name.present? && date.present?

    talks.where("talks.speaker_name ilike ?", name)
         .where(meetings: { date: ...date })
         .reorder("meetings.date desc")
         .first
  end

  # The members a user sees on the roster. "Hide moved members" is the user's saved preference, and it drops members
  # missing from the unit's most recent import, but not those added by hand since. A unit that has never been imported
  # has no notion of a member who has moved out, so nothing is hidden for one.
  # @param [User] user
  # @return [ActiveRecord::Relation<Member>]
  def visible_members_for(user)
    return members unless user.hide_moved_members? && last_synced_on?

    members.current_since(last_synced_on)
  end

  # @return [Integer]
  def talk_count
    talks.count
  end

  private

  # An id a version recorded: the record's value before the change or, for one just created, its first value.
  def recorded_id_sql(column)
    "COALESCE(object->>'#{column}', object_changes->'#{column}'->>1)::bigint"
  end
end
