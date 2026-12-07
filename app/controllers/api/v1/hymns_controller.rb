module Api
  module V1
    class HymnsController < BaseController
      Hymns = ::Edify::Hymns

      # GET /api/v1/hymns?q=follow&limit=50
      # Hymns from the hymnbook in number order: every hymn without `q`, the hymn numbered `q` when it is digits (with
      # or without "#"), otherwise those whose title contains every word of `q`. See Edify::Hymns.search. Each gives
      # when the unit last sang it (Songs::LastSung).
      def index
        authorize :hymn, :index?

        query = params[:q]
        query = query.squish if query.is_a?(String)
        limit = integer_param(:limit, Hymns::SEARCH_DEFAULT_LIMIT)
        error = query_error(query) || limit_error(limit)
        return invalid_request(error) if error

        render json: {
          query: query,
          limit: limit,
          hymns: ::HymnSerializer.list(Hymns.search(query, limit: limit), unit: current_unit),
        }
      end

      private

      # @return [String, nil] a message when q is given but isn't text of an allowed length
      def query_error(query)
        return if !params.key?(:q) || (query.is_a?(String) && Hymns::SEARCH_QUERY_LENGTH.cover?(query.length))

        "q must be from #{Hymns::SEARCH_QUERY_LENGTH.min} to #{Hymns::SEARCH_QUERY_LENGTH.max} characters."
      end

      # @return [String, nil] a message when the limit is missing or too small. It has no maximum.
      def limit_error(limit)
        return if limit && limit >= Hymns::SEARCH_MIN_LIMIT

        "limit must be a whole number of at least #{Hymns::SEARCH_MIN_LIMIT}."
      end
    end
  end
end
