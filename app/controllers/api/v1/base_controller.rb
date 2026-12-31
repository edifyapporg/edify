module Api
  module V1
    # The base for Edify's JSON API (#315). Every request authenticates with a personal access token sent as
    # `Authorization: Bearer <token>`. The user, and from them the unit, come only from that token, never from the URL
    # or parameters. Every action is authorized with Pundit, and every error has the shape
    # `{ "error": { "code": ..., "message": ... } }`.
    class BaseController < ::ActionController::API
      include ::Pundit::Authorization

      BEARER_PATTERN = /\ABearer (\S+)\z/
      ISO_DATE_PATTERN = /\A\d{4}-\d{2}-\d{2}\z/
      # The only dry_run values accepted: JSON booleans, or their strings from a query or form. Anything else is refused
      # rather than guessed at, because this flag decides whether a write is saved.
      DRY_RUN_VALUES = { true => true, "true" => true, false => false, "false" => false }.freeze

      # A request parameter that can't be used. Raise it with the message for the client; it is answered as a 422
      # invalid_request.
      class InvalidRequest < ::StandardError; end

      # The change history's details come from the token, so they are set after it is read. Naming
      # set_paper_trail_controller_info here moves it from where PaperTrail runs it, ahead of everything.
      before_action :authenticate_api_token!, :set_paper_trail_whodunnit, :set_paper_trail_controller_info
      after_action :verify_authorized, except: :route_not_found

      rescue_from ::ActiveRecord::RecordNotFound, with: :record_not_found
      rescue_from ::Pundit::NotAuthorizedError, with: :not_authorized
      rescue_from InvalidRequest, with: ->(error) { invalid_request(error.message) }

      attr_reader :current_api_token

      # Matches any /api/v1 path no other route does, so unknown paths get the same error shape.
      def route_not_found
        render_error(:not_found, "not_found", "No such endpoint.")
      end

      private

      def current_user
        current_api_token&.user
      end

      def current_unit
        current_user&.unit
      end

      # What the change history records about a change made through the API. The user is current_user, PaperTrail's
      # default.
      def info_for_paper_trail
        { via: "api", client: "api_token:#{current_api_token.id}" }
      end

      def authenticate_api_token!
        token = ::ApiToken.authenticate(bearer_token)

        if token.nil?
          response.headers["WWW-Authenticate"] = 'Bearer realm="Edify"'
          render_error(:unauthorized, "invalid_token", "Send a valid API token as 'Authorization: Bearer <token>'.")
        elsif !token.scope?(:read)
          render_error(:forbidden, "insufficient_scope", "This API token does not have read access.")
        elsif !token.user.assigned_to_unit?
          render_error(:forbidden, "no_unit", "Your Edify account is not assigned to a unit.")
        else
          token.touch_last_used!
          @current_api_token = token
        end
      end

      # A before_action for every endpoint that changes anything. Every token can read; only some can write.
      def require_write_scope!
        return if current_api_token.scope?(:write)

        render_error(:forbidden, "insufficient_scope",
                     "This API token can only read. Create one with read and write access under Settings > API Tokens.")
      end

      # Every write previews by default and saves only when the request sends dry_run as false (dev/api.md). Call it
      # after authorizing and before building anything, so a bad value is refused before any work is done.
      # @return [Boolean] true when absent
      # @raise [InvalidRequest] when the value isn't in DRY_RUN_VALUES, so a bad value can never be read as false
      def dry_run?
        return true unless params.key?(:dry_run)

        DRY_RUN_VALUES.fetch(params[:dry_run]) { raise InvalidRequest, "dry_run must be true or false." }
      end

      def bearer_token
        request.authorization.to_s[BEARER_PATTERN, 1]
      end

      def not_authorized
        render_error(:forbidden, "forbidden", "Your role does not have access to this.")
      end

      def record_not_found
        render_error(:not_found, "not_found", "Not found.")
      end

      def invalid_request(message)
        render_error(:unprocessable_content, "invalid_request", message)
      end

      # @param result [ApiWrite::Result] a refused write
      def render_refusal(result)
        render json: { error: { code: result.code, message: result.error, **result.details } },
               status: ::ApiWrite::REFUSAL_STATUSES.fetch(result.code)
      end

      # Accepts plain digits only. Kernel#Integer would also read "010" as octal 8, "0x10" as 16 and "1_2" as 12.
      # @return [Integer, nil] the default when absent, nil unless the value is plain digits
      def integer_param(name, default)
        return default unless params.key?(name)

        value = params[name]
        value.to_i if value.is_a?(String) && value.match?(/\A\d+\z/)
      end

      # @return [String, nil] a message when the value is missing or outside the range
      def range_error(name, value, range)
        "#{name} must be a whole number from #{range.min} to #{range.max}." unless value && range.cover?(value)
      end

      # @return [Date, nil] nil unless the value is a real date written as YYYY-MM-DD
      def parse_date(value)
        ::Date.iso8601(value) if value.is_a?(String) && value.match?(ISO_DATE_PATTERN)
      rescue ::Date::Error
        nil
      end

      def date_message(name)
        "#{name} must be a date written as YYYY-MM-DD."
      end

      def render_error(status, code, message)
        render json: { error: { code: code, message: message } }, status: status
      end
    end
  end
end
