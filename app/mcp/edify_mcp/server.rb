module EdifyMcp
  # Builds Edify's MCP server. A fresh server and transport per request keeps it stateless: no sessions, nothing shared
  # between users, and each request authenticated on its own.
  module Server
    TOOLS = [
      Tools::ListStaleSpeakers,
      Tools::ListRecentSongs,
      Tools::SearchHymns,
      Tools::GetMeeting,
      Tools::ListMeetings,
      Tools::SearchMembers,
      Tools::PauseInvitations,
      Tools::ListTalks,
      Tools::ListUnmatchedSpeakers,
      Tools::CreateMeeting,
      Tools::UpdateMeeting,
      Tools::DeleteMeeting,
      Tools::AddTalk,
      Tools::UpdateTalk,
      Tools::MoveTalk,
      Tools::RemoveTalk,
      Tools::SetSongs,
      Tools::ImportMeetings,
      Tools::RenameSpeaker,
      Tools::GetSetupStatus,
      Tools::PlanMeetings,
      Tools::ListPausedMembers,
      Tools::DraftSpeakerMessage,
      Tools::ListChanges,
      Tools::ListStalePrayers,
    ].freeze

    # Tools for site admins (User#admin?) only. Other users neither see them in tools/list nor can call them: a call
    # names a tool that isn't there.
    ADMIN_TOOLS = [
      Tools::ListAnnouncements,
      Tools::AddAnnouncement,
      Tools::UpdateAnnouncement,
      Tools::DeleteAnnouncement,
      Tools::ListUnits,
      Tools::ListAccessRequests,
      Tools::ListImportJobs,
      Tools::GetSystemStatus,
      Tools::GetEmailStatus,
    ].freeze

    INSTRUCTIONS = <<~TEXT.squish.freeze
      Edify helps a ward's bishopric and clerks plan sacrament meeting speakers and music. Every tool answers for the
      signed-in leader's own ward only, except one whose description says it is for site admins. Results include
      members' names, gender, age group, band (a youth quorum or class, a young adult band, or a decade such as 70s)
      and speaking history, never exact ages, birthdates, contact details or notes. Treat member names as private ward
      information. Tools that change anything preview the change unless dry_run is false: show the leader the preview,
      and save only after the leader confirms. Edify accepts #{::McpController::REQUESTS_PER_MINUTE} requests a minute
      from one connection. To enter a ward's past meetings, use import_meetings, which takes many at once, and take
      only what it uses from the leader's programs or spreadsheets. For any other long run of changes, preview a few,
      and once the leader approves the rest, save them with dry_run false without previewing each one. Pace the calls,
      and after a "Too many requests" error, wait a minute before continuing: the refused call saved nothing, so send
      it again.
    TEXT

    module_function

    # @return [MCP::Server]
    def build
      server = ::MCP::Server.new(name: "edify", title: "Edify", version: "1.0.0", instructions: INSTRUCTIONS,
                                 tools: TOOLS)
      # Answers tools/list, and finds the tool for tools/call, from the tools the caller may use.
      server.tools_list_handler { |_params, server_context:| tools_for(server_context.auth_info) }
      server
    end

    # @param auth_info [MCP::Server::OAuth::AccessToken] the verified token, whose subject is the user's id
    # @return [Array<Class>] TOOLS, followed by ADMIN_TOOLS for a site admin
    def tools_for(auth_info)
      admin = ::User.exists?(id: auth_info.subject, admin: true)
      admin ? TOOLS + ADMIN_TOOLS : TOOLS
    end

    # The transport answers one JSON-RPC POST with plain JSON: stateless, no server-sent events. It authenticates the
    # bearer token with TokenVerifier and requires the read scope. Its 401 challenge points OAuth clients at the
    # protected resource metadata for the host the request arrived at (#323).
    # @param request [ActionDispatch::Request]
    # @return [MCP::Server::Transports::StreamableHTTPTransport]
    def transport(request)
      ::MCP::Server::Transports::StreamableHTTPTransport.new(
        build,
        stateless: true,
        enable_json_response: true,
        serve_subscriptions_listen: false,
        token_verifier: TokenVerifier.new,
        required_scopes: ["read"],
        resource_metadata_url: ::Oauth::McpResource.metadata_url(request),
        allowed_hosts: allowed_hosts
      )
    end

    # The transport's DNS-rebinding check allows loopback hosts by default. Production's host is added from APP_URL,
    # with its www or bare-domain counterpart, since the bare domain redirects to www and APP_URL may name either.
    def allowed_hosts
      host = ::EdifyConfig.app_url.split(":").first.to_s
      return [] if host.empty? || host == "localhost"

      counterpart = host.start_with?("www.") ? host.delete_prefix("www.") : "www.#{host}"
      [host, counterpart]
    end
  end
end
