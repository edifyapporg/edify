module Api
  module V1
    class HymnsController < BaseController
      Hymns = ::Edify::Hymns

      # GET /api/v1/hymns?q=follow&limit=50
      # Hymns from the hymnbook in number order: every hymn without `q`, the hymn numbered `q` when it is digits (with
      # or without "#"), otherwise those whose title contains every word of `q`. See Edify::Hymns.search.
      def index
        authorize :hymn, :index?

        query = params[:q]
        query = query.squish if query.is_a?(String)
        limit = integer_param(:limit, Hymns::SEARCH_DEFAULT_LIMIT)
        error = query_error(query) || range_error(:limit, limit, Hymns::SEARCH_LIMIT_RANGE)
        return invalid_request(error) if error

        render json: {
          query: query,
          limit: limit,
          hymns: Hymns.search(query, limit: limit).map { |hymn| ::HymnSerializer.call(hymn) },
        }
      end

      private

      # @return [String, nil] a message when q is given but isn't text of an allowed length
      def query_error(query)
        return if !params.key?(:q) || (query.is_a?(String) && Hymns::SEARCH_QUERY_LENGTH.cover?(query.length))

        "q must be from #{Hymns::SEARCH_QUERY_LENGTH.min} to #{Hymns::SEARCH_QUERY_LENGTH.max} characters."
      end
    end
  end
end
