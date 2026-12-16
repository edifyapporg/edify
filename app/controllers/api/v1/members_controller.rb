module Api
  module V1
    class MembersController < BaseController
      QUERY_LENGTH = ::Member::SEARCH_QUERY_LENGTH
      DEFAULT_LIMIT = ::Member::SEARCH_DEFAULT_LIMIT
      LIMIT_RANGE = ::Member::SEARCH_LIMIT_RANGE

      before_action :require_write_scope!, only: :pause

      # GET /api/v1/members?q=smith&limit=25
      # Members of the user's unit whose name contains every word of `q`, alphabetically, from the same roster as the
      # members page. Returns name, gender, age group, band and any pause in effect (MemberSerializer).
      def index
        authorize ::Member, :index?

        # Read by hand rather than with params.expect, so a missing or non-text q gets the API's 422 error shape.
        raw_query = params[:q]
        query = raw_query.squish if raw_query.is_a?(String)
        limit = integer_param(:limit, DEFAULT_LIMIT)
        error = query_error(query) || range_error(:limit, limit, LIMIT_RANGE)
        return invalid_request(error) if error

        members = current_unit.visible_members_for(current_user).matching_name(query).alphabetized.limit(limit)
                              .includes(::MemberSerializer::PRELOAD)

        render json: {
          query: query,
          limit: limit,
          members: members.map { |member| ::MemberSerializer.call(member) },
        }
      end

      # POST /api/v1/members/pause with member (the name), paused_until (a date, or null to end the pause) and dry_run
      # Pauses suggestions to invite the member to speak, or ends a pause. See Members::PauseInvitations and
      # docs/api.md, "Writes".
      def pause
        authorize ::Member, :update?
        dry_run = dry_run?
        paused_until = paused_until_param

        result = ::Members::PauseInvitations.call(user: current_user, member: params[:member],
                                                  paused_until: paused_until, dry_run: dry_run, via: "api",
                                                  client: "api_token:#{current_api_token.id}")
        return render_refusal(result) if result.refused?

        render json: result.body
      end

      private

      # Required, so that leaving it out never ends a pause by accident.
      # @return [Date, nil] nil to end the pause
      def paused_until_param
        unless params.key?(:paused_until)
          raise InvalidRequest, "paused_until is required: a date, or null to end the pause."
        end
        return if params[:paused_until].nil?

        parse_date(params[:paused_until]) ||
          raise(InvalidRequest, "paused_until must be a date written as YYYY-MM-DD, or null.")
      end

      # @return [String, nil]
      def query_error(query)
        return if query && QUERY_LENGTH.cover?(query.length)

        "q must be from #{QUERY_LENGTH.min} to #{QUERY_LENGTH.max} characters."
      end
    end
  end
end
