class AccountSecurityMailer < ApplicationMailer
  # @param api_token [ApiToken] the token just created
  def api_token_created(api_token)
    @api_token = api_token
    @user = api_token.user
    mail(to: @user.email)
  end

  # @param user [User] the leader who chose Allow on the OAuth consent screen
  # @param application [OauthApplication] the client the leader allowed
  # @param loopback [Boolean] whether the client finished connecting on the leader's own computer, as Claude Code does
  # @param write [Boolean] whether the leader let the client add, change and remove things
  def app_connected(user, application, loopback:, write: false)
    @user = user
    @application = application
    @loopback = loopback
    @write = write
    mail(to: @user.email)
  end
end
