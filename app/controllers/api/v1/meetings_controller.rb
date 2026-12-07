module Api
  module V1
    class MeetingsController < BaseController
      before_action :require_write_scope!, only: %i[create update destroy]

      # GET /api/v1/meetings?from=2026-11-01&to=2027-01-31
      # The unit's meetings in the range, earliest first, with their schedulers, speakers and songs. `from` defaults to
      # today and `to` to Meeting::DEFAULT_LISTING_DAYS after `from`; the range may span at most
      # Meeting::MAX_LISTING_DAYS.
      def index
        authorize ::Meeting, :index?

        from = params.key?(:from) ? parse_date(params[:from]) : ::Date.current
        return invalid_request(date_message(:from)) unless from

        to = params.key?(:to) ? parse_date(params[:to]) : from + ::Meeting::DEFAULT_LISTING_DAYS
        error = to ? ::Meeting.listing_range_error(from, to) : date_message(:to)
        return invalid_request(error) if error

        meetings = current_unit.meetings.listed_between(from, to)

        render json: {
          from: from,
          to: to,
          meetings: meetings.map { |meeting| ::MeetingSummarySerializer.call(meeting) },
        }
      end

      # GET /api/v1/meetings/2026-11-08
      # One meeting of the unit, with its scheduler, the people taking part, its talks and its songs.
      def show
        authorize ::Meeting, :show?

        date = parse_date(params[:date])
        return invalid_request(date_message(:date)) unless date

        meeting = current_unit.meetings.includes(:talks, :songs, :scheduler).find_by!(date: date)
        render json: ::MeetingSerializer.call(meeting)
      end

      # POST /api/v1/meetings with date, meeting_type, and optionally scheduler and dry_run
      # Previews, or with dry_run false creates, one meeting. See Meetings::Create and docs/api.md, "Writes".
      def create
        authorize ::Meeting, :create?
        authorize ::Meeting, :change_scheduler? if params.key?(:scheduler)
        dry_run = dry_run?

        date = parse_date(params[:date])
        return invalid_request(date_message(:date)) unless date

        result = ::Meetings::Create.call(
          user: current_user, date: date, meeting_type: params[:meeting_type], scheduler: params[:scheduler],
          dry_run: dry_run, via: "api", client: "api_token:#{current_api_token.id}"
        )
        return render_refusal(result) if result.refused?

        render json: result.body, status: dry_run ? :ok : :created
      end

      # PATCH /api/v1/meetings/2026-11-08 with any of meeting_type, scheduler and the contributors (presider, conductor,
      # chorister, organist, opening_prayer, closing_prayer), and dry_run
      # Changes only the fields given. See Meetings::Update and docs/api.md, "Writes".
      def update
        authorize ::Meeting, :update?
        fields = ::Meetings::Update::FIELDS.select { params.key?(it) }.index_with { params[it] }
        authorize ::Meeting, :change_scheduler? if fields.key?(:scheduler)
        dry_run = dry_run?
        date = parse_date(params[:date])
        return invalid_request(date_message(:date)) unless date

        result = ::Meetings::Update.call(user: current_user, date: date, dry_run: dry_run, via: "api",
                                         client: "api_token:#{current_api_token.id}", **fields)
        return render_refusal(result) if result.refused?

        render json: result.body
      end

      # DELETE /api/v1/meetings/2026-11-08 with dry_run
      # Deletes the meeting and its songs; refused while it has talks. See Meetings::Destroy and docs/api.md, "Writes".
      def destroy
        authorize ::Meeting, :destroy?
        dry_run = dry_run?
        date = parse_date(params[:date])
        return invalid_request(date_message(:date)) unless date

        result = ::Meetings::Destroy.call(user: current_user, date: date, dry_run: dry_run, via: "api",
                                          client: "api_token:#{current_api_token.id}")
        return render_refusal(result) if result.refused?

        render json: result.body
      end
    end
  end
end
