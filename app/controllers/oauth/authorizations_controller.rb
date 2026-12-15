module Oauth
  # Doorkeeper's sign-in and consent step (#323), in Edify's layout. After Doorkeeper's own sign-in check, and before
  # any consent is shown or recorded, it refuses:
  #
  # - an admin impersonating a leader, whose consent would mint tokens owned by that leader and outliving the
  #   impersonation;
  # - a user with no unit, whom the MCP endpoint wouldn't serve, so no token is issued that /mcp would only answer
  #   with 401, which a client takes as a cue to ask for consent again;
  # - any `resource` other than the MCP endpoint (RFC 8707).
  #
  # Then it resolves the client's Client ID Metadata Document. This signed-in step is the only place Edify fetches
  # one: the token and revoke endpoints, which anyone can call, only look up clients already resolved here. A document
  # that couldn't be fetched, with no saved copy to fall back on, gets a 503 page asking the leader to try again, since
  # the client's site is probably having a passing outage. One that was fetched but can't be used is left to Doorkeeper,
  # which answers invalid_client.
  #
  # The leader, not the client, decides whether a connection can write. A leader whose role can change something sees
  # a checkbox for it, ticked when the client asked for write. On Allow, the scopes granted are the ones requested, with
  # write added or removed to match the checkbox. RFC 6749 lets the token carry scopes other than those requested, and
  # the token response names them. Other leaders are never granted write.
  #
  # Every redirect back to the client, Allow or Deny, names Edify as the issuer in an `iss` parameter (RFC 9207), so a
  # client that talks to several authorization servers can tell which one answered and isn't fooled by a mix-up attack.
  class AuthorizationsController < ::Doorkeeper::AuthorizationsController
    layout "application"

    before_action :refuse_impersonation, :refuse_without_unit, :refuse_other_resources,
                  :resolve_client_metadata_document, only: [:new, :create]

    private

    # Doorkeeper's last step, which either redirects to the client or renders. Only a plain query redirect gets `iss`:
    # Edify issues codes, never fragment responses, and a form_post response carries its parameters in the form.
    def redirect_or_render(auth)
      return super unless auth.redirectable? && !::Doorkeeper.config.api_only && !pre_auth.form_post_response?

      uri = auth.redirect_uri
      return super if ::URI.parse(uri).fragment

      redirect_to ::Doorkeeper::OAuth::Authorization::URIBuilder.uri_with_query(uri, iss: request.base_url),
                  allow_other_host: true
    end

    # Doorkeeper's hook after a code is issued. Denials and token refreshes never reach it.
    def after_successful_authorization(context)
      super
      loopback = ::OauthApplication.loopback_redirect?(::URI.parse(pre_auth.redirect_uri))
      ::AccountSecurityMailer.app_connected(current_user, pre_auth.client.application,
                                            loopback: loopback, write: pre_auth.scopes.exists?("write")).deliver_later
    end

    # Doorkeeper builds the authorization from these, so on Allow the scope is the one the leader chose.
    def pre_auth_params
      permitted = super
      permitted[:scope] = granted_scope(permitted[:scope]) if action_name == "create"
      permitted
    end

    # @param requested [String, nil] the scopes the consent form carried, as Doorkeeper's space-separated string
    # @return [String]
    def granted_scope(requested)
      scopes = requested.to_s.split - ["write"]
      scopes |= ["read"]
      scopes << "write" if current_user.api_write_access? && params[:allow_write] == "1"
      scopes.join(" ")
    end

    def refuse_impersonation
      return if true_user == current_user

      render_unavailable "Stop impersonating to connect an app",
                         "Apps can only be connected by leaders signed in as themselves."
    end

    def refuse_without_unit
      return if current_user.assigned_to_unit?

      render_unavailable "Connecting apps needs a ward",
                         "Your Edify account isn't assigned to a ward yet, so there's nothing for an app to read."
    end

    def refuse_other_resources
      resource = params[:resource]
      return if resource.blank? || ::Oauth::McpResource.matches?(resource, request)

      render_unavailable "This connection can't be made",
                         "The app asked for access to something other than Edify's MCP server. Try connecting " \
                         "again with #{::Oauth::McpResource.url(request)} as the server URL.",
                         status: :bad_request
    end

    def resolve_client_metadata_document
      client_id = params[:client_id]
      return unless ::Oauth::ClientIdMetadataDocument.client_id?(client_id)

      document = ::Oauth::ClientIdMetadataDocument.new(client_id)
      return if document.application || document.failure != :unreachable

      render_unavailable "Couldn't reach #{::URI.parse(client_id).host}",
                         "Edify couldn't look up the app that's asking to connect. Please try again in a few minutes.",
                         status: :service_unavailable
    end

    def render_unavailable(title, message, status: :forbidden)
      render "oauth/authorizations/unavailable", locals: { title: title, message: message }, status: status
    end
  end
end
