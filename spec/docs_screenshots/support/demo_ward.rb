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

  # The start and end of a the ward's Individuals tab, as it looks pasted: LCR's menus, then the members, then the count.
  LCR_EXCERPT = <<~TEXT.freeze
    Leader and Clerk Resources
    Member List
    Individuals	Households
    Name	Gender	Age	Birth Date	Phone Number	E-mail
    Abbott, Ruby	F	16	4 Jun 2010
    Bennett, James	M	52	19 Sep 1974	555-0142	james.bennett@example.com
    Bennett, Laura	F	51	2 Feb 1975	555-0143	laura.bennett@example.com
    Carter, Emily	F	34	11 Jul 1992	555-0178	emily.carter@example.com
    …
    Walsh, Teresa	F	60	28 Oct 1966	555-0119	teresa.walsh@example.com
    Count: 35
  TEXT

  attr_reader :unit, :users, :members, :meetings, :imports, :access_request

  def self.build = new.tap(&:build)

  def build
    @unit = ::Unit.create!(name: "Maple Grove Ward", first_synced_on: TODAY - 120, last_synced_on: TODAY - 3)
    @members = MEMBERS.each_with_index.to_h do |(name, gender, birth_year), index|
      [name, member(name, gender, birth_year, phone_number: format("555-01%02d", index + 10))]
    end
    @users = LEADERS.to_h do |first, last, role|
      [last.downcase.to_sym, ::User.create!(first_name: first, last_name: last, role: role, unit: unit,
                                            email: "#{first}.#{last}@example.com".downcase, password: "password",
                                            confirmed_at: TODAY - 120, announcements_last_read_at: TODAY + 1,
                                            meetings_list_last_viewed_at: TODAY, created_at: TODAY - 120,
                                            hide_moved_members: false)]
    end
    @meetings = {}
    build_past_meetings
    build_upcoming_meetings
    build_imports
    build_access_request
    build_member_changes
    # Creating users and access requests sends notifications, which would show as unread.
    ::Noticed::Notification.update_all(read_at: Time.current, seen_at: Time.current)
    self
  end

  # The bishop, who signs in for most screenshots.
  def bishop = users.fetch(:hughes)

  def sunday(weeks_from_now) = TODAY.next_occurring(:sunday) + (weeks_from_now * 7)

  # The organist, who has an account and has asked to join the ward.
  def requester = access_request.user

  # A user who has signed up and confirmed an email address but has no ward yet.
  def self.newcomer(first_name: "Emily", last_name: "Carter")
    ::User.create!(first_name: first_name, last_name: last_name, email: "#{first_name}.#{last_name}@example.com".downcase,
                   password: "password", confirmed_at: TODAY - 1, announcements_last_read_at: TODAY + 1)
  end

  private

  # A complete record going back a few months, so "last spoke" and "last sung" have something to say.
  def build_past_meetings
    # Two of these names match no member: a visiting high councilor, and a nickname typed for one.
    meeting(-22, :sacrament_meeting, songs: 0,
                                     talks: ["Okafor, Ada", "Lindqvist, Erik", "Fischer, Paul",
                                             ["Whitaker, Gordon", "High Council Speaker", "Ministering"],
                                             ["Bro. Walsh", nil, "Gratitude"], ["Nguyen, Linh", nil, "Prayer"]])
    meeting(-5, :testimony_meeting, songs: 1)
    meeting(-4, :sacrament_meeting, talks: [["Nguyen, Linh", nil, "Charity never faileth"], "Reyes, Isabel", "Coleman, Marcus"], songs: 2)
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
    record.versions.update_all(created_at: changed)
    meetings[weeks_from_now] = record
  end

  # The ward's imports so far: the first ones when it was set up, and this month's, where two rows failed.
  def build_imports
    clerk = users.fetch(:ellis)
    @imports = [
      import(4, :individuals, bishop, TODAY - 120, rows: 31, good: 27, ignored: 4, seconds: 9),
      import(5, :households, bishop, TODAY - 120, rows: 17, good: 17, seconds: 4, minute: 50),
      import(11, :individuals, clerk, TODAY - 31, rows: 33, good: 29, ignored: 4, seconds: 10),
      import(14, :individuals, clerk, TODAY - 3, rows: 35, good: 29, bad: 2, ignored: 4, seconds: 11,
                                                 errors: [row_error(14, "Lindqvist, Anna", "Gender can't be blank"),
                                                          row_error(22, "Reyes, Mateo", "Birth year can't be blank")]),
    ]
  end

  # Each import has a fixed number, which the pictures show, where the database's own would change from run to run.
  def import(id, kind, owner, day, rows:, good:, seconds:, bad: 0, ignored: 0, errors: nil, minute: 42)
    started = day.in_time_zone.change(hour: 19, min: minute)
    unit.import_jobs.create!(id: id, kind: kind, owner: owner, status: errors ? :failed : :finished, row_count: rows,
                             succeeded_count: good, failed_count: bad, ignored_count: ignored,
                             started_at: started, elapsed_seconds: seconds, error_message: errors&.to_json,
                             created_at: started, updated_at: started + seconds)
  end

  # The shape the importer stores a row it couldn't save in.
  def row_error(row, name, message)
    { title: "Member could not be saved",
      detail: { row_index: row, attributes: { name: name }, messages: [message] } }
  end

  # Someone imported as a member: in the ward since the first import, unless `created_on` says otherwise, and in the
  # latest import, unless `synced_on` says otherwise. An email made from the name, as LCR lists one for most members.
  def member(name, gender, birth_year, created_on: TODAY - 120, synced_on: TODAY - 3, phone_number: nil)
    last, first = name.split(", ")
    unit.members.create!(name: name, gender: gender, birth_year: birth_year, baptized: true, synced_on: synced_on,
                         phone_number: phone_number, email: "#{first.split.first}.#{last}@example.com".downcase,
                         created_at: created_on.in_time_zone.change(hour: 19), updated_at: created_on)
  end

  # What a few months of imports leave behind: a family that moved in, one that moved out, and a member whose name
  # LCR now lists in full, which leaves two records for her. One member has asked not to speak for a while.
  def build_member_changes
    member("Adams, Noah", :male, 1996, created_on: TODAY - 60, phone_number: "555-0161")
    member("Baker, Lucy", :female, 1953, synced_on: TODAY - 31, phone_number: "555-0162")
    member("Sato, Mei Tanaka", :female, 1983, created_on: TODAY - 3, phone_number: "555-0136")
    members.fetch("Sato, Mei").update!(synced_on: TODAY - 31)

    paused = members.fetch("Nguyen, Linh")
    paused.update!(paused_on: TODAY - 12, paused_until: (TODAY - 12) >> 3, paused_by: bishop.id)
    paused.notes.create!(date: TODAY - 12, content: "Expecting a baby in April. Asked not to speak until summer.")
    paused.notes.create!(date: TODAY - 70, content: "Happy to speak on short notice.")
  end

  def build_access_request
    user = self.class.newcomer(first_name: "Teresa", last_name: "Walsh")
    @access_request = ::AccessRequest.create!(user: user, unit: unit, created_at: (TODAY - 1).in_time_zone.change(hour: 20))
  end

  def add_song(meeting, song_type, number)
    meeting.songs.create!(song_type: song_type, title: ::Edify::Hymns.song_title(number))
  end
end
