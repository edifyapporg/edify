# A personal access token a user creates so the CLI or an MCP client can reach Edify's API without their password
# (#315). Only a SHA-256 digest of the token is stored. The plaintext is available from #plaintext_token on the
# instance that created it, for showing to the user once, and can never be recovered afterwards.
#
# A token is usable until it is revoked or reaches its optional expiry. Scopes default to read-only. Write access is
# chosen when the token is created, and only offered to users whose role can change something (User#api_write_access?).
class ApiToken < ApplicationRecord
  PREFIX = "edify_".freeze
  SCOPES = %w[read write].freeze
  LAST_USED_THROTTLE = 5.minutes
  # How long a new token lasts, by the code the settings form submits. Labels live in config/locales/en.yml under
  # models.api_token.expiry_choices.
  EXPIRY_CHOICES = {
    "30d" => 30.days,
    "90d" => 90.days,
    "1y" => 1.year,
    "never" => nil,
  }.freeze
  DEFAULT_EXPIRY = "90d".freeze
  # The scopes a new token gets, by the code the settings form submits. Every token can read.
  ACCESS_CHOICES = {
    "read" => %w[read],
    "read_write" => %w[read write],
  }.freeze

  belongs_to :user

  # A code from EXPIRY_CHOICES. Assigning one sets expires_at from now. Code that sets expires_at directly can skip it.
  attribute :expires_in, :string

  # Whether the user ticked the form's box confirming they have reviewed the General Handbook's guidance on member
  # privacy and AI tools (#369). Not stored: every token created through the form has it. Only an explicit false is
  # refused, so code that creates tokens directly can leave it unset; the settings controller always sets it.
  attribute :guidance_acknowledged, :boolean

  # A code from ACCESS_CHOICES. Assigning one sets scopes. Code that sets scopes directly can skip it.
  attribute :access, :string

  attr_reader :plaintext_token

  before_validation :assign_token, on: :create
  after_create_commit :send_created_email

  validates :name, presence: true, length: { maximum: 100 }
  validates :token_digest, presence: true, uniqueness: true
  validates :expires_in,
            inclusion: { in: EXPIRY_CHOICES.keys, message: I18n.t("models.api_token.expiry_not_offered") },
            allow_nil: true
  validates :access, inclusion: { in: ACCESS_CHOICES.keys }, allow_nil: true
  validate :scopes_are_known
  validate :write_is_allowed, on: :create
  validate :user_is_assigned_to_unit, on: :create
  validate :expires_in_the_future, on: :create
  validate :guidance_is_acknowledged, on: :create

  strip_attributes

  scope :active, -> { where(revoked_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }
  # Active tokens first, then revoked and expired ones, newest first within each group (#377). The CASE uses the
  # same test as the active scope.
  ACTIVE_FIRST_SQL = "CASE WHEN revoked_at IS NULL AND (expires_at IS NULL OR expires_at > ?) THEN 0 ELSE 1 END".freeze
  scope :active_first, lambda {
    order(Arel.sql(sanitize_sql_array([ACTIVE_FIRST_SQL, Time.current]))).order(created_at: :desc)
  }

  # @param [String, nil] token the plaintext token from an Authorization header
  # @return [ApiToken, nil] the matching token, or nil if it is unknown, revoked or expired
  def self.authenticate(token)
    return if token.blank?

    active.find_by(token_digest: digest(token))
  end

  # @param [String] token
  # @return [String]
  def self.digest(token)
    ::OpenSSL::Digest::SHA256.hexdigest(token)
  end

  def active?
    !revoked? && !expired?
  end

  def access=(code)
    super
    self.scopes = ACCESS_CHOICES[code] if ACCESS_CHOICES.key?(code)
  end

  def expires_in=(code)
    super
    self.expires_at = EXPIRY_CHOICES[code]&.from_now if EXPIRY_CHOICES.key?(code)
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def revoked?
    revoked_at.present?
  end

  def revoke!
    update!(revoked_at: Time.current) unless revoked?
  end

  # @param [String, Symbol] scope
  def scope?(scope)
    scopes.include?(scope.to_s)
  end

  # Records that the token was just used, writing at most once per LAST_USED_THROTTLE so every request is not a
  # write. Skips validations and leaves updated_at alone, since using a token is not editing it.
  def touch_last_used!
    return if last_used_at.present? && last_used_at > LAST_USED_THROTTLE.ago

    update_column(:last_used_at, Time.current)
  end

  private

  # However the token was made, the user hears about it, in case someone else made it (#396).
  def send_created_email
    ::AccountSecurityMailer.api_token_created(self).deliver_later
  end

  attr_writer :plaintext_token

  def assign_token
    return if token_digest.present?

    self.plaintext_token = "#{PREFIX}#{::SecureRandom.base58(32)}"
    self.token_digest = self.class.digest(plaintext_token)
  end

  def expires_in_the_future
    return if expires_at.nil? || expires_at > Time.current

    errors.add(:expires_at, "must be in the future")
  end

  def guidance_is_acknowledged
    return unless guidance_acknowledged == false

    errors.add(:base, I18n.t("models.api_token.guidance_not_acknowledged"))
  end

  def scopes_are_known
    if scopes.blank?
      errors.add(:scopes, "must include at least one scope")
    elsif (unknown = scopes - SCOPES).any?
      errors.add(:scopes, "include unknown scopes: #{unknown.join(', ')}")
    end
  end

  def write_is_allowed
    return if user.nil? || !scope?(:write) || user.api_write_access?

    errors.add(:base, I18n.t("models.api_token.write_not_allowed"))
  end

  def user_is_assigned_to_unit
    return if user.nil? || user.assigned_to_unit?

    errors.add(:user, "must be assigned to a unit to create an API token")
  end
end
