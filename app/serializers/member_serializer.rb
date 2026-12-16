# A member found by name: the member's name, gender, age group and band, and whether the member's speaking invitations
# are paused. The band (Member#band) narrows an adult's age only to a decade. Never an age, birth year, birthdate,
# contact details, notes or member id (#315). See docs/api.md.
class MemberSerializer
  # Load the leader who set each pause with the members, so listing them adds no query per member.
  PRELOAD = [:pausing_user].freeze

  # @param member [Member]
  # @return [Hash]
  def self.call(member)
    {
      name: member.name,
      gender: member.gender,
      group: member.age_group,
      band: member.band,
      **current_pause(member),
    }
  end

  # The pause in effect, as Member#paused? has it: its last day, when it was set and the name of the leader who set
  # it, never that leader's id or record. All nil when the member isn't paused, including after a pause has ended.
  # @param member [Member]
  # @return [Hash]
  def self.current_pause(member)
    return { paused_until: nil, paused_on: nil, paused_by: nil } unless member.paused?

    { paused_until: member.paused_until, paused_on: member.paused_on, paused_by: member.pausing_user&.name }
  end
  private_class_method :current_pause
end
