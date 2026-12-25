module Units
  # The first steps of setting up a ward, and which are done, for the home page's checklist (home/_setup_checklist).
  class SetupChecklist
    # @param unit [Unit]
    def initialize(unit:)
      @unit = unit
    end

    # Whether an import has saved any members. Only an import sets a member's synced_on, so members added by hand don't
    # count, and an import with some bad rows does.
    # @return [Boolean]
    def members_imported?
      return @members_imported if defined?(@members_imported)

      @members_imported = unit.members.where.not(synced_on: nil).exists?
    end

    # @return [Boolean]
    def meeting_added?
      return @meeting_added if defined?(@meeting_added)

      @meeting_added = unit.meetings.exists?
    end

    # @return [Boolean]
    def others_joined?
      unit.users.many?
    end

    # Whether to stop showing the checklist. Others joining is optional: a leader may use Edify alone.
    # @return [Boolean]
    def finished?
      members_imported? && meeting_added?
    end

    private

    attr_reader :unit
  end
end
