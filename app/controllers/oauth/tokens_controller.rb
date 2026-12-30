module Oauth
  # Doorkeeper's token endpoint (#323), refusing any `resource` other than the MCP endpoint (RFC 8707). Claude sends
  # `resource` on both the code exchange and refreshes.
  #
  # A client is stored only when a leader first authorizes it, so a trusted client ID document Edify hasn't seen yet
  # is not stored, and Doorkeeper would answer invalid_client. Such a client can hold no code or refresh token, so the
  # true answer is invalid_grant, and Muse's setup portal needs that answer: it tests the endpoint by sending a made-up
  # code with a document Edify has never seen, and stops if the client is refused. Nothing is fetched or stored here.
  class TokensController < ::Doorkeeper::TokensController
    GRANTS_FOR_UNSEEN_DOCUMENTS = %w[authorization_code refresh_token].freeze

    before_action :refuse_other_resources, only: :create
    before_action :refuse_grants_from_unseen_documents, only: :create

    private

    def refuse_other_resources
      resource = params[:resource]
      return if resource.blank? || ::Oauth::McpResource.matches?(resource, request)

      render json: { error: "invalid_target", error_description: "Edify issues tokens only for its MCP endpoint." },
             status: :bad_request
    end

    def refuse_grants_from_unseen_documents
      return unless unseen_document_client?

      response.headers["Cache-Control"] = "no-store"
      render json: { error: "invalid_grant", error_description: "That code or refresh token isn't valid." },
             status: :bad_request
    end

    # A public client naming a trusted document Edify has never stored. A client that authenticates, with a secret or
    # an Authorization header, is left to Doorkeeper.
    def unseen_document_client?
      client_id = params[:client_id].to_s
      GRANTS_FOR_UNSEEN_DOCUMENTS.include?(params[:grant_type]) && params[:client_secret].blank? &&
        request.authorization.blank? && ::Oauth::ClientIdMetadataDocument.client_id?(client_id) &&
        !::OauthApplication.exists?(uid: client_id)
    end
  end
end
