module Meetings
  # Enters many past meetings at once, with their talks and songs, so a ward new to Edify can bring in its history (see
  # dev/api.md, "Writes"). The caller has already checked the write scope and that the leader may create meetings,
  # talks and songs.
  #
  # Each meeting is built in memory with its talks and songs and checked before anything is saved, so a preview shows
  # the whole batch without saving, and a commit saves every meeting or none. A date that already has a meeting is
  # skipped, not refused, so importing the same batch again changes nothing.
  #
  # Each meeting may also name its contributors (presider, conductor, chorister, organist and the prayers), as free text
  # by the names Meetings::Update takes.
  #
  # Only past meetings (up to today) are imported, with no scheduler: the scheduler is the leader who finds a meeting's
  # speakers, which matters only while it is being planned.
  class Import
    # The most meetings one import takes, so a leader can read the whole preview: half a year of Sundays.
    MAX_MEETINGS = 26
    MEETING_KEYS = ["date", "meeting_type", "talks", "songs", *::Meeting::CONTRIBUTOR_FIELDS.keys.map(&:to_s)].freeze
    TALK_KEYS = %w[speaker topic purpose].freeze
    ISO_DATE_PATTERN = /\A\d{4}-\d{2}-\d{2}\z/

    # One meeting of the import: the meeting to create, built but not saved, and its changes; or the meeting already on
    # its date, which is skipped; or why it can't be imported.
    Planned = ::Data.define(:label, :date, :meeting, :existing, :changes, :error) do
      def self.refused(label, error)
        new(label: label, date: nil, meeting: nil, existing: nil, changes: [], error: error)
      end
    end

    # @param user [User] the leader importing the meetings
    # @param meetings [Object] an Array of Hashes, each with date, meeting_type, and optionally talks and songs
    # @param dry_run [Boolean]
    # @param via [String] "api" or "mcp", for the log
    # @param client [String] the API token or OAuth app the request came through, for the log
    # @return [ApiWrite::Result]
    def self.call(**)
      new(**).call
    end

    def initialize(user:, meetings:, dry_run:, via:, client:)
      @user = user
      @meetings = meetings
      @dry_run = dry_run
      @via = via
      @client = client
    end

    def call
      error = batch_error
      return refused(error) if error

      planned = plan_all
      refusals = planned.select(&:error)
      return refused_meetings(refusals) if refusals.any?

      to_create = planned.select(&:meeting)
      return conflict unless dry_run || save(to_create.map(&:meeting))

      answer(planned)
    end

    private

    attr_reader :user, :meetings, :dry_run, :via, :client

    def unit
      user.unit
    end

    def batch_error
      return if meetings.is_a?(::Array) && meetings.size.between?(1, MAX_MEETINGS)

      "meetings must be a list of 1 to #{MAX_MEETINGS} meetings. Import a longer history in several batches."
    end

    # @return [Array<Planned>] in the order given
    def plan_all
      entries = meetings.map { stringify(it) }
      dates = entries.map { parse_date(it["date"]) if it.is_a?(::Hash) }
      existing = unit.meetings.where(date: dates.compact).index_by(&:date)
      repeated = dates.compact.tally.select { |_date, count| count > 1 }.keys

      planned = entries.each_with_index.map do |entry, index|
        label = "meeting #{index + 1}#{" (#{dates[index].iso8601})" if dates[index]}"
        plan(entry, label, dates[index], existing, repeated)
      end
      add_member_matches(planned)
    end

    # @return [Planned]
    def plan(entry, label, date, existing, repeated)
      error = entry_error(entry, date, repeated)
      return Planned.refused(label, error) if error

      on_date = existing[date]
      return Planned.new(label: label, date: date, meeting: nil, existing: on_date, changes: [], error: nil) if on_date

      build(entry, label, date)
    end

    # @return [String, nil] why the meeting can't be imported, before building it
    def entry_error(entry, date, repeated)
      return "Each meeting must be an object with date and meeting_type." unless entry.is_a?(::Hash)

      unknown = entry.keys - MEETING_KEYS
      return "A meeting can't include #{unknown.join(', ')}. Use #{MEETING_KEYS.join(', ')}." if unknown.any?
      return "date must be a real date, as YYYY-MM-DD." unless date
      return "The date is in the future, and only past meetings can be imported." if date > ::Date.current
      return "Another meeting in this import has the same date." if date.in?(repeated)

      meeting_type_error(entry["meeting_type"])
    end

    def meeting_type_error(meeting_type)
      return if ::Meeting.meeting_types.key?(meeting_type)

      "meeting_type must be one of #{::Meeting.meeting_types.keys.join(', ')}. Ask which kind of meeting it was " \
        "rather than guessing."
    end

    # @return [Planned] the meeting built with its talks and songs, or why it can't be
    def build(entry, label, date)
      meeting = ::Meeting.new(unit: unit, date: date, meeting_type: entry["meeting_type"])
      error = assign_contributors(meeting, entry)
      return Planned.refused(label, error) if error

      changes = [::ApiWrite.change("create", "meeting", before: nil, after: details(meeting))]
      error = build_talks(meeting, entry["talks"], changes) || build_songs(meeting, entry["songs"], changes) ||
              invalid_records(meeting)
      return Planned.refused(label, error) if error

      Planned.new(label: label, date: date, meeting: meeting, existing: nil, changes: changes, error: nil)
    end

    # @return [String, nil] why a contributor can't be imported
    def assign_contributors(meeting, entry)
      ::Meeting::CONTRIBUTOR_FIELDS.each do |field, attribute|
        value = entry[field.to_s]
        return "#{field} must be a name, or null to leave it empty." unless value.nil? || value.is_a?(::String)

        meeting.public_send(:"#{attribute}=", value&.squish.presence)
      end
      nil
    end

    # The meeting's own fields and contributors, without its program, as Meetings::Update shows them.
    def details(meeting)
      ::MeetingSerializer.attributes(meeting).merge(contributors: ::MeetingSerializer.contributors(meeting))
    end

    # @return [String, nil] why the talks can't be imported
    def build_talks(meeting, talks, changes)
      return if talks.nil?
      return "talks must be a list of talks, in program order." unless talks.is_a?(::Array)
      return ::Talk.new.errors.generate_message(:base, :general_conference) if talks.any? && meeting.general_conference?

      talks.map { stringify(it) }.each_with_index do |talk, index|
        error = talk_error(talk, meeting)
        return "Talk #{index + 1} #{error}" if error

        built = meeting.talks.build(speaker_name: talk["speaker"].squish, topic: talk["topic"],
                                    purpose: talk["purpose"], position: index + 1)
        changes << ::ApiWrite.change("create", "talk", before: nil, after: ::TalkSerializer.call(built))
      end
      nil
    end

    def talk_error(talk, meeting)
      return "must be an object with the speaker's name." unless talk.is_a?(::Hash)

      unknown = talk.keys - TALK_KEYS
      return "can't include #{unknown.join(', ')}. Use #{TALK_KEYS.join(', ')}." if unknown.any?

      speaker = talk["speaker"]
      return "needs the speaker's name." unless speaker.is_a?(::String) && speaker.squish.present?
      return "repeats #{speaker.squish}, who already speaks in this meeting." if speaker?(meeting, speaker)

      %w[topic purpose].each do |key|
        value = talk[key]
        return "#{key} must be text, or null to leave it empty." unless value.nil? || value.is_a?(::String)
      end
      nil
    end

    def speaker?(meeting, speaker)
      meeting.talks.any? { it.speaker_name.casecmp?(speaker.squish) }
    end

    # @return [String, nil] why the songs can't be imported
    def build_songs(meeting, songs, changes)
      return if songs.nil?

      resolved = ::Songs::Titles.new(stringify(songs))
      return resolved.error if resolved.error

      plan = ::Songs::Update::Plan.new(meeting, resolved.titles, resolved.hymn_matches)
      changes.concat(plan.changes)
      nil
    end

    # @return [String, nil] the first validation message among the meeting, its talks and its songs
    def invalid_records(meeting)
      [meeting, *meeting.talks, *meeting.songs].each do |record|
        return record.errors.full_messages.to_sentence unless record.valid?
      end
      nil
    end

    # Adds to each talk created its member_match: how its speaker's name matches the ward's members, as
    # Talk#match_member will link it on save: "one", "none" or "several". Only the count, never the members.
    # One query covers every speaker.
    # @return [Array<Planned>]
    def add_member_matches(planned)
      names = planned.filter_map(&:meeting).flat_map { it.talks.map(&:speaker_name) }.uniq
      counts = names.empty? ? {} : unit.members.where(name: names).group(:name).count
      planned.each do |entry|
        entry.changes.each do |change|
          next unless change[:record] == "talk"

          change[:member_match] =
            { 0 => "none", 1 => "one" }.fetch(counts.fetch(change[:after][:speaker], 0), "several")
        end
      end
    end

    # @return [Boolean] false when another request created a meeting on one of the dates first. Every record was
    #   checked before saving, so the date is the only thing that can have become invalid since: the unique index
    #   catches a race the validation lost.
    def save(to_create)
      ::Meeting.transaction { to_create.each(&:save!) }
      to_create.each { log(it) }
      true
    rescue ::ActiveRecord::RecordNotUnique, ::ActiveRecord::RecordInvalid
      false
    end

    def log(meeting)
      [meeting, *meeting.talks, *meeting.songs].each do |record|
        ::ApiWrite.log(via: via, client: client, user: user, action: "create", record: record)
      end
    end

    # A meeting's list of changes, then the meetings skipped because their dates already have one, each in date order.
    def answer(planned)
      created = planned.select(&:meeting).sort_by(&:date)
      skipped = planned.select(&:existing).sort_by(&:date)
      body = {
        dry_run: dry_run,
        meetings: created.map { { date: it.date, changes: it.changes } },
        skipped: skipped.map { { date: it.date, meeting_type: it.existing.meeting_type } },
      }
      ::ApiWrite::Result.new(body: body, error: nil, code: nil, details: {})
    end

    def refused_meetings(refusals)
      count = refusals.size
      message = "Nothing was imported, because #{count} of the #{meetings.size} meetings can't be. " +
                refusals.map { "#{it.label.upcase_first}: #{it.error}" }.join(" ")
      refused(message, details: { meetings: refusals.map { { meeting: it.label, error: it.error } } })
    end

    def conflict
      refused("Another change created a meeting on one of these dates during the import, so nothing was imported. " \
              "Import again to skip that date.", code: :conflict)
    end

    # @return [Date, nil]
    def parse_date(value)
      ::Date.iso8601(value) if value.is_a?(::String) && value.match?(ISO_DATE_PATTERN)
    rescue ::Date::Error
      nil
    end

    # MCP arguments arrive with symbol keys and API parameters with string keys; anything not a Hash is left alone.
    def stringify(value)
      value.is_a?(::Hash) ? value.transform_keys(&:to_s) : value
    end

    def refused(...)
      ::ApiWrite::Result.refused(...)
    end
  end
end
