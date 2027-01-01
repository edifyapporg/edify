# A member in a list of those who haven't prayed lately (Members::StalePrayers): name, gender, age group, band, last
# prayer, and the last day of any pause on speaking invitations. Never an age, birth year, birthdate, contact details or
# notes (#315). See dev/api.md.
class StalePrayerSerializer
  # @param entry [Members::StalePrayers::Entry]
  # @return [Hash]
  def self.call(entry)
    member = entry.member
    {
      name: member.name,
      gender: member.gender,
      group: member.age_group,
      band: member.band,
      last_prayer_date: entry.last_prayer_date,
      paused_until: member.paused? ? member.paused_until : nil,
    }
  end
end
