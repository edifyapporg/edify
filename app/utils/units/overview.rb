module Units
  # Every ward in Edify with what a site admin needs to see which ones need help, for the list_units MCP tool: counts
  # and dates only, never a member's or user's name or record. Wards that need attention come first, then by name.
  class Overview
    DEFAULT_LIMIT = 100
    MAX_LIMIT = 500
    # What can be wrong with a ward, in the order a row gives them:
    # - no_bishopric: no user has the bishopric role, so nobody can approve a request for access.
    # - never_imported: its membership has never been imported.
    # - nothing_planned: it has no meeting after today.
    FLAGS = %w[no_bishopric never_imported nothing_planned].freeze

    # One ward. `created_on` is when it was set up in Edify, which tells a new ward from a stuck one. `users_by_role`
    # has a count for every role, and `no_role` for users in the ward without one. `last_active_on` is the last sign
    # that anyone used the ward (nil if none), an estimate, since sign-ins aren't recorded.
    Row = ::Data.define(:name, :created_on, :users_by_role, :member_count, :last_imported_on,
                        :future_meeting_count, :last_active_on) do
      # @return [Array<String>] the FLAGS that apply
      def flags
        raised = {
          "no_bishopric" => users_by_role.fetch("bishopric").zero?,
          "never_imported" => last_imported_on.nil?,
          "nothing_planned" => future_meeting_count.zero?,
        }
        FLAGS.select { raised.fetch(it) }
      end
    end

    # @return [Array<Row>] every ward
    def call
      ::Unit.all.map { row(it) }.sort_by { [it.flags.any? ? 0 : 1, it.name.downcase] }
    end

    private

    def row(unit)
      Row.new(
        name: unit.name,
        created_on: unit.created_at.to_date,
        users_by_role: users_by_role(unit),
        member_count: member_counts.fetch(unit.id, 0),
        last_imported_on: unit.last_synced_on,
        future_meeting_count: future_meeting_counts.fetch(unit.id, 0),
        last_active_on: [last_views[unit.id], last_meeting_changes[unit.id]].compact.max&.to_date
      )
    end

    def users_by_role(unit)
      roles = ::User.roles.keys.index_with { user_counts.fetch([unit.id, it], 0) }
      roles.merge("no_role" => user_counts.fetch([unit.id, nil], 0))
    end

    # Each count is one query for all wards, however many there are.
    # @return [Hash{Array(Integer, String) => Integer}] by unit id and role
    def user_counts
      @user_counts ||= ::User.where.not(unit_id: nil).group(:unit_id, :role).count
    end

    # Members still in the ward: those in its last import or added by hand since, as Unit#visible_members_for counts
    # them for a leader who hides moved members, or all of them if it has never been imported.
    def member_counts
      @member_counts ||= ::Member.joins(:unit)
                                 .where("units.last_synced_on IS NULL OR " \
                                        "#{::Member::LAST_KNOWN_IN_UNIT_ON_SQL} >= units.last_synced_on")
                                 .group(:unit_id).count
    end

    def future_meeting_counts
      @future_meeting_counts ||= ::Meeting.future.group(:unit_id).count
    end

    # When any of each ward's users last viewed the meetings list.
    def last_views
      @last_views ||= ::User.where.not(unit_id: nil).group(:unit_id).maximum(:meetings_list_last_viewed_at)
    end

    # When any of each ward's meetings last changed. Changing a talk or song touches its meeting.
    def last_meeting_changes
      @last_meeting_changes ||= ::Meeting.group(:unit_id).maximum(:updated_at)
    end
  end
end
