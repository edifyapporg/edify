module Api
  module V1
    class TalksController < BaseController
      DEFAULT_LIMIT = ::Talk::LISTING_DEFAULT_LIMIT
      LIMIT_RANGE = ::Talk::LISTING_LIMIT_RANGE
      TEXT_LENGTH = ::Talk::FILTER_TEXT_LENGTH
      # Marks a parameter that was given but is not usable, as distinct from one that was left out.
      INVALID = Object.new.freeze

      before_action :require_write_scope!, only: %i[create update move destroy]

      # GET /api/v1/talks?speaker=smith&purpose=missionary&from=2025-01-01&to=2025-12-31&limit=50
      # The unit's talks, newest first, optionally narrowed by speaker (every word in the name), purpose (contains,
      # ignoring case) and meeting dates (inclusive), as on the talks page.
      def index
        authorize ::Talk, :index?

        speaker = text_param(:speaker)
        purpose = text_param(:purpose)
        from = date_param(:from)
        to = date_param(:to)
        limit = integer_param(:limit, DEFAULT_LIMIT)
        error = filter_error(speaker:, purpose:, from:, to:) || range_error(:limit, limit, LIMIT_RANGE)
        return invalid_request(error) if error

        render json: {
          speaker: speaker,
          purpose: purpose,
          from: from,
          to: to,
          limit: limit,
          talks: current_unit.talks.filtered(speaker:, purpose:, from:, to:).limit(limit)
                             .map { |talk| ::TalkSummarySerializer.call(talk) },
        }
      end

      # POST /api/v1/meetings/2026-11-08/talks with speaker, and optionally topic, purpose and dry_run
      # Adds a talk at the end of the program. See Talks::Add and docs/api.md, "Writes".
      def create
        authorize ::Talk, :create?
        write(::Talks::Add, created_status: :created,
                            speaker: params[:speaker], topic: params[:topic], purpose: params[:purpose])
      end

      # PATCH /api/v1/meetings/2026-11-08/talks/2 with speaker (the current one), and new_speaker, topic or purpose
      # Changes the talk in that position. See Talks::Update.
      def update
        authorize ::Talk, :update?
        fields = %i[new_speaker topic purpose].select { params.key?(it) }.index_with { params[it] }
        write(::Talks::Update, position: position_param, speaker: params[:speaker], **fields)
      end

      # POST /api/v1/meetings/2026-11-08/talks/2/move with speaker (the current one), and new_position, new_date or both
      # Moves the talk in that position to new_position, in its meeting or in the meeting on new_date (at the end when
      # new_position is left out). See Talks::Move.
      def move
        authorize ::Talk, :move?
        write(::Talks::Move, position: position_param, speaker: params[:speaker], new_position: new_position_param,
                             new_date: new_date_param)
      end

      # DELETE /api/v1/meetings/2026-11-08/talks/2 with speaker (the current one)
      # Removes the talk in that position; the later talks move up. See Talks::Remove.
      def destroy
        authorize ::Talk, :destroy?
        write(::Talks::Remove, position: position_param, speaker: params[:speaker])
      end

      private

      # Runs one of the Talks writes for the meeting on the date in the path, and answers with its result.
      # @param created_status [Symbol] the status for a committed write that changed something
      def write(service, created_status: :ok, **arguments)
        dry_run = dry_run?
        date = parse_date(params[:date])
        raise InvalidRequest, date_message(:date) unless date

        result = service.call(user: current_user, date: date, dry_run: dry_run, via: "api",
                              client: "api_token:#{current_api_token.id}", **arguments)
        return render_refusal(result) if result.refused?

        committed_change = !dry_run && result.body[:changes].any?
        render json: result.body, status: committed_change ? created_status : :ok
      end

      # @return [Integer] the talk's position in the program, from 1
      def position_param
        position = integer_param(:position, nil)
        raise InvalidRequest, "position must be a whole number from 1." unless position&.positive?

        position
      end

      # @return [Integer, nil] nil when left out
      def new_position_param
        return unless params.key?(:new_position)

        # A JSON body gives a number; a form or query string gives digits.
        new_position = params[:new_position]
        new_position = integer_param(:new_position, nil) unless new_position.is_a?(::Integer)
        raise InvalidRequest, "new_position must be a whole number from 1." unless new_position&.positive?

        new_position
      end

      # @return [Date, nil] nil when left out
      def new_date_param
        return unless params.key?(:new_date)

        parse_date(params[:new_date]) || raise(InvalidRequest, date_message(:new_date))
      end

      # @return [String, nil, INVALID] the squished text, nil when absent, or INVALID
      def text_param(name)
        return unless params.key?(name)

        value = params[name]
        text = value.squish if value.is_a?(String)
        text && TEXT_LENGTH.cover?(text.length) ? text : INVALID
      end

      # @return [Date, nil, INVALID]
      def date_param(name)
        return unless params.key?(name)

        parse_date(params[name]) || INVALID
      end

      # @return [String, nil]
      def filter_error(speaker:, purpose:, from:, to:)
        { speaker:, purpose: }.each do |name, value|
          return "#{name} must be from #{TEXT_LENGTH.min} to #{TEXT_LENGTH.max} characters." if value.equal?(INVALID)
        end
        { from:, to: }.each { |name, value| return date_message(name) if value.equal?(INVALID) }
        "to must not be before from." if from && to && to < from
      end
    end
  end
end
