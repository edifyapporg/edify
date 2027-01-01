module Meetings
  # Recent changes to a ward's meetings, talks and songs, newest first, read from its history (Unit#history) for the
  # list_changes MCP tool. The caller has already checked HistoryPolicy#index?.
  #
  # The history holds one entry each time a record is saved, with every column. A Change shows only what leaders see:
  # it names the details as the API does, leaves out ids and timestamps, and joins the saves one action makes, such as
  # the two that place a talk elsewhere in the program. Entries that changed nothing leaders see are left out.
  class Changes
    DEFAULT_PERIOD = 7.days
    # Saves of one record by one person and app within this long of each other are taken as one action.
    ONE_ACTION = 2.seconds
    FIELDS = {
      "Meeting" => { "date" => :date, "meeting_type" => :meeting_type, "scheduler_id" => :scheduler,
                     **::Meeting::CONTRIBUTOR_FIELDS.invert.transform_keys(&:to_s) },
      "Talk" => { "meeting_id" => :date, "position" => :position, "speaker_name" => :speaker, "purpose" => :purpose,
                  "topic" => :topic },
      "Song" => { "meeting_id" => :date, "song_type" => :song_type, "title" => :title },
    }.freeze
    # The field that says which talk or song of the meeting a change is to.
    NAMED_BY = { "Talk" => "speaker_name", "Song" => "title" }.freeze

    # @!attribute before [Hash, nil] the fields that changed, as they were; nil for a record just created
    # @!attribute after [Hash, nil] the fields that changed, as they became; nil for a record deleted
    Change = ::Data.define(:changed_at, :changed_by, :via, :app, :action, :record, :date, :name, :before, :after)

    # @param unit [Unit]
    # @param since [Time] only changes made at or after this time
    # @param date [Date, nil] only changes to the meeting on this date, including talks moved to it or away
    def initialize(unit:, since:, date: nil)
      @unit = unit
      @since = since
      @date = date
    end

    # @return [Array<Change>]
    def call
      changes = actions.filter_map { change(it) }.reverse
      date ? changes.select { dates_of(it).include?(date) } : changes
    end

    private

    attr_reader :unit, :since, :date

    def versions
      @versions ||= unit.history.where(created_at: since..).order(:created_at, :id).to_a
    end

    # The versions of each action, oldest first. The next save of a record joins its last action when it is an update
    # by the same person and app, soon enough after.
    # @return [Array<Array<PaperTrail::Version>>]
    def actions
      latest = {}
      versions.each_with_object([]) do |version, actions|
        record = [version.item_type, version.item_id]
        if latest[record] && same_action?(latest[record].last, version)
          latest[record] << version
        else
          actions << (latest[record] = [version])
        end
      end
    end

    def same_action?(earlier, later)
      earlier.event == "update" && later.event == "update" &&
        later.created_at - earlier.created_at <= ONE_ACTION &&
        [earlier.whodunnit, earlier.via, earlier.client] == [later.whodunnit, later.via, later.client]
    end

    # @param action [Array<PaperTrail::Version>]
    # @return [Change, nil] nil when nothing leaders see changed
    def change(action)
      version = action.last
      fields = changed_fields(action)
      return if fields.empty?

      latest = latest_values(version)
      Change.new(changed_at: version.created_at, changed_by: user_names[version.whodunnit.to_i],
                 via: version.via, app: app_names[version.client], action: version.event,
                 record: version.item_type.downcase, date: date_of(version, latest),
                 name: latest[NAMED_BY[version.item_type]],
                 before: (fields.transform_values(&:first) unless version.event == "create"),
                 after: (fields.transform_values(&:last) unless version.event == "destroy"))
    end

    # @return [Hash{Symbol => Array}] each field's value before the action and after it
    def changed_fields(action)
      columns = action.map { it.object_changes.to_h }.reduce do |all, changes|
        all.merge(changes) { |_column, (first, _), (_, last)| [first, last] }
      end
      type = action.last.item_type
      columns.slice(*FIELDS.fetch(type).keys).reject { |_column, (before, after)| before == after }
             .to_h { |column, values| [FIELDS.fetch(type)[column], values.map { shown(column, it) }] }
    end

    def shown(column, value)
      case column
      when "meeting_id" then meeting_dates[value]
      when "scheduler_id" then user_names[value]
      when "date" then value&.to_date
      else value
      end
    end

    # The record's columns after the change or, for one deleted, before it.
    def latest_values(version)
      changes = version.object_changes.to_h
      return version.object.to_h if version.event == "destroy"

      version.object.to_h.merge(changes.transform_values(&:last))
    end

    def date_of(version, latest)
      version.item_type == "Meeting" ? latest["date"]&.to_date : meeting_dates[latest["meeting_id"]]
    end

    # Every date the change concerns: a talk moved, or a meeting given another date, has two.
    def dates_of(change)
      [change.date, change.before&.dig(:date), change.after&.dig(:date)]
    end

    # The date of each of the ward's meetings by id, including those deleted since.
    # @return [Hash{Integer => Date}]
    def meeting_dates
      @meeting_dates ||= deleted_meeting_dates.merge(unit.meetings.pluck(:id, :date).to_h)
    end

    def deleted_meeting_dates
      unit.history.where(item_type: "Meeting", event: "destroy").to_h { [it.item_id, it.object["date"].to_date] }
    end

    # The names of the people who made the changes, and of schedulers before and after. A deleted user has none.
    # @return [Hash{Integer => String}]
    def user_names
      @user_names ||= begin
        schedulers = versions.flat_map { it.object_changes.to_h["scheduler_id"].to_a }
        ::User.where(id: versions.map(&:whodunnit) + schedulers).to_h { [it.id, it.name] }
      end
    end

    # The names of the connected apps, by the client id a version records. An API token has a name too, but its owner
    # wrote that privately, so it isn't given.
    # @return [Hash{String => String}]
    def app_names
      @app_names ||= ::OauthApplication.where(uid: versions.filter_map(&:client).uniq).pluck(:uid, :name).to_h
    end
  end
end
