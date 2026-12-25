# A made-up ward for the help site's screenshots, with leaders, members and a few months of meetings, so each screen
# shows what it looks like in use. Nothing in it comes from a real ward. The dates are set from TODAY, which the
# screenshot specs freeze, so the pictures come out the same on every run.
class DemoWard
  # A Wednesday, so the next Sunday is still to plan and the last one is past.
  TODAY = Date.new(2027, 3, 10)

  # [first name, last name, role]. Each leader is also on the member list.
  LEADERS = [
    ["Daniel", "Hughes", :bishopric],
    ["Michael", "Torres", :bishopric],
    ["Samuel", "Park", :bishopric],
    ["Robert", "Ellis", :clerk],
    ["Laura", "Bennett", :music],
  ].freeze

  # [name as LCR lists it, gender, birth year]
  MEMBERS = [
    ["Hughes, Daniel", :male, 1971], ["Hughes, Karen", :female, 1973], ["Torres, Michael", :male, 1979],
    ["Torres, Elena", :female, 1981], ["Park, Samuel", :male, 1984], ["Park, Grace", :female, 1986],
    ["Ellis, Robert", :male, 1958], ["Ellis, Margaret", :female, 1960], ["Bennett, Laura", :female, 1975],
    ["Bennett, James", :male, 1974], ["Bennett, Olivia", :female, 2011], ["Carter, Thomas", :male, 1990],
    ["Carter, Emily", :female, 1992], ["Nguyen, David", :male, 1968], ["Nguyen, Linh", :female, 1970],
    ["Nguyen, Andrew", :male, 2009], ["Morales, Sofia", :female, 1995], ["Fischer, Paul", :male, 1949],
    ["Fischer, Ruth", :female, 1951], ["Okafor, Chidi", :male, 1987], ["Okafor, Ada", :female, 1989],
    ["Lindqvist, Erik", :male, 2004], ["Reyes, Isabel", :female, 2008], ["Walsh, Brian", :male, 1965],
    ["Walsh, Teresa", :female, 1966], ["Sato, Kenji", :male, 1982], ["Sato, Mei", :female, 1983],
    ["Price, Hannah", :female, 2001], ["Coleman, Marcus", :male, 1977], ["Abbott, Ruby", :female, 2010],
  ].freeze

  CONTRIBUTORS = {
    presider_name: "Hughes, Daniel", conductor_name: "Torres, Michael", chorister_name: "Bennett, Laura",
    organist_name: "Walsh, Teresa", opening_prayer_name: "Carter, Emily", closing_prayer_name: "Sato, Kenji",
  }.freeze

  HYMNS = {
    opening_hymn: [2, 19, 85, 26, 6, 136],
    sacrament_hymn: [169, 193, 181, 196, 174, 172],
    closing_hymn: [152, 98, 166, 301, 140, 241],
  }.freeze

  attr_reader :unit, :users, :members, :meetings

  def self.build = new.tap(&:build)

  def build
    @unit = ::Unit.create!(name: "Maple Grove Ward", first_synced_on: TODAY - 120, last_synced_on: TODAY - 3)
    @members = MEMBERS.to_h do |name, gender, birth_year|
      [name, unit.members.create!(name: name, gender: gender, birth_year: birth_year, baptized: true,
                                  synced_on: TODAY - 3)]
    end
    @users = LEADERS.to_h do |first, last, role|
      [last.downcase.to_sym, ::User.create!(first_name: first, last_name: last, role: role, unit: unit,
                                            email: "#{first}.#{last}@example.com".downcase, password: "password",
                                            confirmed_at: TODAY - 120, announcements_last_read_at: TODAY + 1,
                                            meetings_list_last_viewed_at: TODAY)]
    end
    # Creating users sends them welcome notifications, which would show as unread.
    ::Noticed::Notification.where(recipient: users.values).update_all(read_at: Time.current, seen_at: Time.current)
    @meetings = {}
    build_past_meetings
    build_upcoming_meetings
    self
  end

  # The bishop, who signs in for most screenshots.
  def bishop = users.fetch(:hughes)

  def sunday(weeks_from_now) = TODAY.next_occurring(:sunday) + (weeks_from_now * 7)

  private

  # A complete record going back a few months, so "last spoke" and "last sung" have something to say.
  def build_past_meetings
    meeting(-22, :sacrament_meeting, talks: ["Okafor, Ada", "Lindqvist, Erik", "Fischer, Paul"], songs: 0)
    meeting(-5, :testimony_meeting, songs: 1)
    meeting(-4, :sacrament_meeting, talks: ["Nguyen, Linh", "Reyes, Isabel", "Coleman, Marcus"], songs: 2)
    meeting(-3, :sacrament_meeting, talks: ["Walsh, Brian", "Abbott, Ruby", "Park, Grace"], songs: 3)
    meeting(-2, :ward_conference, talks: ["Ellis, Margaret", "Torres, Michael", "Hughes, Daniel"], songs: 4)
    meeting(-1, :sacrament_meeting, talks: ["Sato, Mei", "Carter, Thomas"], songs: 5)
  end

  # What a bishopric usually has in front of it: next week done, the week after under way, one with no one assigned,
  # general conference, and one further out just started.
  def build_upcoming_meetings
    meeting(0, :sacrament_meeting, scheduler: :hughes, songs: 0,
                                   talks: [["Price, Hannah", "Youth Speaker", "Prayer"],
                                           ["Morales, Sofia", "Returning Missionary", "The gathering of Israel"],
                                           ["Bennett, James", nil, "Service"]])
    meeting(1, :sacrament_meeting, scheduler: :torres, talks: [["Nguyen, Andrew", "Youth Speaker", "Faith"]],
                                   songs: 1, contributors: CONTRIBUTORS.except(:closing_prayer_name, :opening_prayer_name))
    meeting(2, :sacrament_meeting, contributors: {})
    meeting(3, :general_conference, contributors: {})
    meeting(4, :sacrament_meeting, scheduler: :park, talks: [["Okafor, Chidi", nil, "Gratitude"]], contributors: {})
  end

  def meeting(weeks_from_now, type, talks: [], songs: nil, scheduler: nil, contributors: CONTRIBUTORS)
    date = sunday(weeks_from_now)
    record = unit.meetings.create!(date: date, meeting_type: type, scheduler: scheduler && users.fetch(scheduler),
                                   **contributors)
    talks.each do |name, purpose, topic|
      record.talks.create!(speaker_name: name, member: members[name], purpose: purpose, topic: topic)
    end
    HYMNS.each { |song_type, numbers| add_song(record, song_type, numbers[songs]) } if songs
    # Changed before the bishop last looked, so nothing shows as new.
    changed = [date - 30, TODAY - 7].min
    record.update_columns(created_at: changed, updated_at: changed)
    record.talks.update_all(created_at: changed, updated_at: changed)
    record.songs.update_all(created_at: changed, updated_at: changed)
    meetings[weeks_from_now] = record
  end

  def add_song(meeting, song_type, number)
    meeting.songs.create!(song_type: song_type, title: ::Edify::Hymns.song_title(number))
  end
end
