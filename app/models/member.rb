class Member < ApplicationRecord
  # The youngest anyone can be and still appear in the list of potential speakers. Eight is the floor we
  # chose; baptism is not part of the test.
  MINIMUM_SPEAKER_AGE = 8
  # The age at which a child joins the youth programs: January of the year they turn twelve.
  YOUTH_AGE = 12
  # The age at which someone is spoken to as an adult rather than a youth: June 1 of the year they turn eighteen.
  ADULT_AGE = 18
  # The month a youth becomes an adult in the year they turn ADULT_AGE. Edify doesn't record high school graduation, and
  # June 1 is when most have graduated.
  ADULT_MONTH = 6
  # What the API, MCP tools and leaders call each speaker category: "primary", not "child".
  AGE_GROUPS = { child: "primary", youth: "youth", adult: "adult" }.freeze
  # Finer groups than AGE_GROUPS: the youth quorums and classes, and young adults. Each is a speaker category, narrowed
  # to a gender and to the ages members turn this year. Building on the category keeps the June 1 cutoff in one place:
  # those turning 18 are priests or Gatherers of Light until then. In order, finest first; `young_adults` spans both
  # young-adult bands, so #band never returns it.
  BANDS = {
    "primary" => { category: :child },
    "deacons" => { category: :youth, gender: :male, ages: 12..13 },
    "teachers" => { category: :youth, gender: :male, ages: 14..15 },
    "priests" => { category: :youth, gender: :male, ages: 16.. },
    "builders_of_faith" => { category: :youth, gender: :female, ages: 12..13 },
    "messengers_of_hope" => { category: :youth, gender: :female, ages: 14..15 },
    "gatherers_of_light" => { category: :youth, gender: :female, ages: 16.. },
    "young_adults_18_24" => { category: :adult, ages: ..24 },
    "young_adults_25_29" => { category: :adult, ages: 25..29 },
    "young_adults" => { category: :adult, ages: ..29 },
  }.freeze
  # From 30 on, each decade is a band named for it, such as "30s" or "70s".
  DECADE_BAND = /\A([3-9]|[1-9]\d+)0s\z/
  # Only an import sets synced_on, so a member added by hand counts as in the ward from the day of being added,
  # until an import leaves that member out.
  LAST_KNOWN_IN_UNIT_ON_SQL = "COALESCE(members.synced_on, members.created_at::date)".freeze
  # Limits on a name search, shared by the API and the MCP tools.
  SEARCH_QUERY_LENGTH = (2..100)
  SEARCH_DEFAULT_LIMIT = 25
  SEARCH_LIMIT_RANGE = (1..100)

  has_many :talks, dependent: :nullify
  has_many :notes, dependent: :destroy
  has_many :household_members, dependent: :nullify, inverse_of: :member
  has_many :households, through: :household_members
  belongs_to :unit
  # The leader who paused the member's speaking invitations, recorded by the Pause Invitations buttons and the pause
  # endpoint. Nil when not paused, or when that leader's account is gone.
  belongs_to :pausing_user, class_name: "User", foreign_key: :paused_by, optional: true, inverse_of: false

  enum :gender, { male: 0, female: 1 }

  # A full birthdate, accepted from the importer but never stored. Assigning one sets
  # `birth_year` and lets #under_age? check the exact date. Blank leaves `birth_year` as it was.
  attribute :birthdate, :date

  validates :name, :gender, :birth_year, presence: true
  validates :birth_year, numericality: { only_integer: true, greater_than_or_equal_to: 1900,
                                         less_than_or_equal_to: -> { Date.current.year } },
                         allow_nil: true
  validates :name, uniqueness: { scope: [:unit_id, :birth_year] }, if: :name?
  validate :validate_age

  strip_attributes

  scope :alphabetized, -> { order(:name) }
  # Members whose name contains every word of the query (see ApplicationRecord.matching_every_word).
  scope :matching_name, ->(query) { matching_every_word(:name, query) }
  # Members last known to be in the ward on or after a date, matching #last_known_in_unit_on but filtered in SQL.
  # @param date [Date] usually the date of the unit's latest individuals import, which leaves out those who have moved
  scope :current_since, ->(date) { where("#{LAST_KNOWN_IN_UNIT_ON_SQL} >= ?", date) }
  # Members who carry the New badge, matching #newcomer? but filtered in SQL. The members page's filter applies it
  # through Ransack, which passes along any value in the address other than true or false, so arguments are ignored.
  scope :newcomers, lambda { |*|
    joins(:unit)
      .where("members.created_at::date >= ?", Date.current - 1.year.in_days.floor)
      .where("members.created_at::date IS DISTINCT FROM units.first_synced_on")
      .where("units.last_synced_on IS NULL OR #{LAST_KNOWN_IN_UNIT_ON_SQL} >= units.last_synced_on")
      .where.not(id: Talk.where.not(member_id: nil).select(:member_id))
  }
  scope :with_last_talk_date, lambda {
    from(left_joins(talks: :meeting)
           .select("distinct on (members.id) members.*, meetings.date as last_talk_date")
           .order("members.id, meetings.date desc"), :members)
  }

  # Members with exactly this name, ignoring case.
  scope :named, ->(name) { where("lower(members.name) = ?", name.downcase) }
  # Members whose speaking invitations are paused now, matching #paused? but filtered in SQL.
  scope :paused, -> { where(arel_table[:paused_until].gt(Date.current)) }

  after_save_commit :match_talks, :match_household_members

  # Members in one speaker category, matching #speaker_category but filtered in SQL. Both use the same birth-year
  # cutoffs, so they cannot drift apart.
  # @param category [Symbol] :child, :youth or :adult
  scope :in_speaker_category, lambda { |category|
    case category
    when :child then where(birth_year: earliest_child_birth_year..)
    when :youth then where(birth_year: earliest_youth_birth_year...earliest_child_birth_year)
    when :adult then where(birth_year: ...earliest_youth_birth_year)
    else raise ArgumentError, "unknown speaker category: #{category.inspect}"
    end
  }

  # Members in one band (see BANDS and DECADE_BAND), matching #band but filtered in SQL.
  # @param band [String] such as "deacons", "young_adults" or "70s"
  scope :in_band, lambda { |band|
    definition = band_definition(band)
    members = in_speaker_category(definition[:category])
    members = members.where(gender: definition[:gender]) if definition[:gender]
    members = members.where(birth_year: birth_years_turning(definition[:ages])) if definition[:ages]
    members
  }

  # @param band [String]
  # @return [Boolean] whether .in_band knows this band
  def self.band?(band)
    BANDS.key?(band) || DECADE_BAND.match?(band.to_s)
  end

  # The category, gender and ages that make up a band.
  # @param band [String]
  # @return [Hash] with :category, and :gender and :ages where the band narrows them
  def self.band_definition(band)
    BANDS.fetch(band) do
      decade = band.to_s[DECADE_BAND, 1]&.to_i&.*(10)
      raise ArgumentError, "unknown band: #{band.inspect}" unless decade

      { category: :adult, ages: decade..(decade + 9) }
    end
  end

  # The birth years of those turning one of these ages this year.
  # @param ages [Range]
  # @return [Range]
  def self.birth_years_turning(ages)
    year = Date.current.year
    (ages.end && (year - ages.end))..(ages.begin && (year - ages.begin))
  end

  # Anyone born in or after this year is a child: they join the youth programs in January of the year they turn 12.
  # @return [Integer]
  def self.earliest_child_birth_year
    Date.current.year - (YOUTH_AGE - 1)
  end

  # Anyone born in or after this year, and not a child, is a youth: they are spoken to as an adult from June 1 of the
  # year they turn 18. Until then, those turning 18 this year are still youth.
  # @return [Integer]
  def self.earliest_youth_birth_year
    today = Date.current
    today.month >= ADULT_MONTH ? today.year - (ADULT_AGE - 1) : today.year - ADULT_AGE
  end

  # The year of a birthdate given as text or a Date, cast the way the birthdate attribute casts it.
  # @return [Integer, nil]
  def self.birth_year_from(value)
    ::ActiveModel::Type::Date.new.cast(value)&.year
  end

  # The one member a household directory entry or a talk of this name should link to, or nil when guessing would be
  # unsafe. When one of the namesakes is in the ward as of the latest individuals import and the rest have moved out,
  # the name means that one: the household directory lists only the people in the ward now, and a talk is most likely to
  # be theirs.
  # Two current namesakes stay unlinked: attaching a household or a talk to the wrong person is worse than leaving it
  # unattached.
  # @param namesakes [Enumerable<Member>] the unit's members of one name
  # @param last_synced_on [Date, nil] the date of the unit's latest individuals import
  # @return [Member, nil]
  def self.namesake_match(namesakes, last_synced_on)
    namesakes = namesakes.to_a
    return namesakes.first if namesakes.one?
    return if last_synced_on.nil?

    current = namesakes.select { |member| member.last_known_in_unit_on >= last_synced_on }
    current.first if current.one?
  end

  # The "Last talk" sort on the members page: anyone paused right now goes last, and within each group those who have
  # never spoken (nulls sort first) and then those who spoke longest ago come first.
  LAST_TALK_SORTS = ["current_paused_until asc", "last_talk_date asc", "name asc"].freeze

  # The column computed by .with_last_talk_date. It is not on the table, so Ransack can't sort by it without this.
  ransacker :last_talk_date do
    Arel.sql("members.last_talk_date")
  end

  # paused_until, but only while the pause is still running, as #paused? has it. A pause that has ended is nil.
  ransacker :current_paused_until do
    Arel.sql("CASE WHEN members.paused_until > #{connection.quote(Date.current)} THEN members.paused_until END")
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[baptized birth_year current_paused_until gender last_talk_date name synced_on]
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[newcomers]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[]
  end

  # The age the member turns this calendar year. Only the birth year is stored, so their exact age is unknown.
  # @return [Integer, nil]
  def age_this_year
    birth_year && (Date.current.year - birth_year)
  end

  # @return [String] e.g. "Female, turns 35 this year"
  def bio
    return gender.to_s.titleize if birth_year.nil?

    "#{gender.to_s.titleize}, turns #{age_this_year} this year"
  end

  # Keeps the year of any full birthdate assigned, and leaves `birth_year` alone when it is blank.
  def birthdate=(value)
    super
    self.birth_year = birthdate.year if birthdate
  end

  # @return [Boolean]
  def created_on_first_sync?
    created_at.to_date == unit.first_synced_on
  end

  # @return [Date, nil]
  def last_talk_date
    return attributes["last_talk_date"] if attributes.key?("last_talk_date")

    talks.joins(:meeting).maximum("meetings.date")&.to_date
  end

  # @return [Boolean]
  def new_member?
    time_in_unit.present? && time_in_unit < 1.year
  end

  # Whether the member carries the New badge: new to the ward, still in it, and yet to speak.
  # @return [Boolean]
  def newcomer?
    new_member? && !not_in_most_recent_sync? && last_talk_date.nil?
  end

  # The last import that included the member or, for one added by hand and never imported, the day the record was made.
  # @return [Date]
  def last_known_in_unit_on
    synced_on || created_at&.to_date || Date.current
  end

  # @return [Boolean]
  def not_in_most_recent_sync?
    return false if unit.last_synced_on.blank? # a unit that has never imported has nothing to be missing from

    last_known_in_unit_on < unit.last_synced_on
  end

  # @return [Boolean]
  def paused?
    paused_until? && paused_until > Date.current
  end

  # @return [ActiveSupport::Duration]
  def time_in_unit
    return @time_in_unit if defined?(@time_in_unit)
    # If member was created on the first sync, we don't know how long they have been a member of the unit
    return @time_in_unit = nil if created_on_first_sync?

    @time_in_unit = (Date.current - created_at.to_date).to_i.days
  end

  # Too young to be offered as a speaker, and so not worth storing. Age is the only test: a child of eight
  # can be invited to speak whether or not they have been baptized. The import has a full birthdate and checks it
  # exactly. The member forms ask only for a birth year, so there the test is turning eight this year or earlier.
  # @return [Boolean]
  def under_age?
    return birthdate > MINIMUM_SPEAKER_AGE.years.ago.to_date if birthdate.present?

    birth_year.present? && age_this_year < MINIMUM_SPEAKER_AGE
  end

  # The speaker category as clients name it.
  # @return [String] "primary", "youth" or "adult"
  def age_group
    AGE_GROUPS.fetch(speaker_category)
  end

  # The finest band the member belongs to, as .in_band names it: a youth quorum or class, a young-adult band or a
  # decade. Nil without a birth year, which only an unsaved member can lack.
  # @return [String, nil] such as "primary", "teachers", "young_adults_25_29" or "70s"
  def band
    return if birth_year.nil?

    fine_band = BANDS.except("young_adults").find { |_band, definition| in_band_definition?(definition) }&.first
    fine_band || "#{age_this_year / 10 * 10}s"
  end

  # Which of the three groups a speaker is invited and prepared as. Each is asked to speak for a different
  # length and gets its own wording.
  # @return [Symbol] :child, :youth or :adult
  def speaker_category
    return :child if child?
    return :youth if youth?

    :adult
  end

  # @return [Boolean] not yet old enough for the youth programs, which a child joins in the year they turn 12
  def child?
    birth_year.present? && birth_year >= self.class.earliest_child_birth_year
  end

  # @return [Boolean]
  def youth?
    birth_year.present? && !child? && birth_year >= self.class.earliest_youth_birth_year
  end

  # The adults of the household, whom a child or youth is invited alongside.
  # @return [Array<Member>]
  def parents
    households.flat_map { |household| household.parents.filter_map(&:member) }.uniq - [self]
  end

  private

  # @param definition [Hash] from .band_definition
  def in_band_definition?(definition)
    speaker_category == definition[:category] &&
      (definition[:gender].nil? || gender.to_sym == definition[:gender]) &&
      (definition[:ages].nil? || definition[:ages].cover?(age_this_year))
  end

  # Claims the unit's unlinked talks of this name, unless another member shares the name and .namesake_match can't
  # tell which one they mean. Talks already linked to a namesake keep their link.
  def match_talks
    namesakes = unit.members.where(name: name)
    return unless Member.namesake_match(namesakes, unit.last_synced_on) == self

    unit.talks.where(speaker_name: name, member_id: nil).update_all(member_id: id)
  end

  # The household directory is imported separately and may name someone before their member record
  # exists, or after it was merged away. Claiming the entry on save keeps the two halves together
  # without waiting for the next import.
  #
  # Where the unit has two members of one name, the entry goes to the one still in the ward, as
  # .namesake_match decides; the importer draws the same line. If both are current, no link can be
  # trusted, so any existing one is released rather than left pointing at whichever record happened to
  # be saved first. Merging the duplicate away saves the survivor, which claims the entry back.
  def match_household_members
    entries = HouseholdMember.where(household: unit.households, name: name)
    namesakes = unit.members.where(name: name)
    match = Member.namesake_match(namesakes, unit.last_synced_on)
    linked_to_a_namesake = entries.where(member_id: namesakes.select(:id))

    if match
      entries.unmatched.or(linked_to_a_namesake).update_all(member_id: match.id)
    else
      linked_to_a_namesake.update_all(member_id: nil)
    end
  end

  def validate_age
    return unless under_age?

    errors.add(birthdate.present? ? :birthdate : :birth_year, "member is not old enough")
  end
end
