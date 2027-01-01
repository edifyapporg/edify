# Edify API conventions

Edify's JSON API (`/api/v1`) and MCP endpoint (`/mcp`) let the [edify CLI](https://github.com/edifyapporg/edify-cli)
and AI assistants answer leaders' questions (#315). Follow these conventions for every endpoint and MCP tool, so
clients can rely on one shape and reviewers have something to check against.

What clients see (the endpoints, their parameters, how talks, songs, scheduler and pauses behave, and the error
codes) is documented for leaders who write scripts in the help site's
[API reference](../docs/connected-apps/api-reference.md). This file is how to build to it. A change to an endpoint's
parameters, answers or errors updates that page in the same PR.

## Authentication and scope

- Every request carries a personal access token as `Authorization: Bearer <token>`, created under
  **Settings > API Tokens** (`ApiToken`). `Api::V1::BaseController` and `EdifyMcp::TokenVerifier` check it.
- `/mcp` also accepts OAuth access tokens a leader authorized for an MCP client (see "OAuth for MCP clients").
  `EdifyMcp::TokenVerifier` tells the two apart by the personal token's `edify_` prefix, and applies the same unit
  and MCP access checks to both.
- Creating a token requires ticking a box confirming the leader has reviewed the General Handbook's guidance on
  member privacy and AI tools (#369). Refer to the Handbook only generally and link its main page
  (`EdifyConfig.general_handbook_url`): never quote it or cite section numbers, which change without notice.
- The user, and from the user the unit, come **only from the token**. No endpoint or tool takes a `unit_id`; tests
  check that one supplied is ignored (API) or refused (MCP). The one exception is the site admins' MCP tools that
  answer across wards, which still take no `unit_id` (see "Admin tools").
- Every action is authorized with Pundit (`verify_authorized`), using the same policy the web UI uses for the same
  data. A role sees through the API exactly what it sees in the UI.
- Every token has the `read` scope, which read endpoints require. Write endpoints and MCP write tools also require
  `write` (see "Writes"). A leader chooses write access when creating a personal token, or on the consent screen when
  connecting an app, and it is offered only to roles that can change something (`User#api_write_access?`: the
  bishopric, clerks and music leaders). Pundit still decides each change.

## OAuth for MCP clients

claude.ai and ChatGPT can't send a pasted token, so Edify is also an OAuth authorization server (Doorkeeper, #323,
#402), following the MCP authorization spec as Claude's and ChatGPT's clients implement it:

- **Discovery:** an unauthenticated `/mcp` request gets `401` with
  `WWW-Authenticate: Bearer resource_metadata="…/.well-known/oauth-protected-resource/mcp", scope="read"`. That
  protected resource metadata (`Oauth::ProtectedResourceMetadataController`, also served at the root well-known path)
  names the `/mcp` URL as the `resource` and this host as the only authorization server, whose
  `/.well-known/oauth-authorization-server` (`Oauth::MetadataController`) lists the endpoints and
  advertises S256 PKCE, public clients (`token_endpoint_auth_methods_supported: ["none"]`) and Client ID Metadata
  Documents.
- **Clients** identify themselves with a Client ID Metadata Document: an https `client_id` URL whose JSON names the
  client and its redirect URIs. `Oauth::AuthorizationsController` resolves it through
  `Oauth::ClientIdMetadataDocument` at the signed-in authorize step only, accepting only `claude.ai` and `chatgpt.com`
  URLs and re-fetching after a day; the public token and revoke endpoints only look up clients already resolved. There
  is no dynamic client registration, and no page for registering clients by hand. Every client is public (PKCE, no
  client authentication at the token endpoint), even though ChatGPT's document
  (`https://chatgpt.com/oauth/client.json`) prefers `private_key_jwt`: it also supports `none`, which is all Edify
  advertises.
- **Flow:** authorization code with required S256 PKCE, behind the Devise sign-in and a consent screen that names the
  client and the redirect host. Consent is refused while an admin is impersonating, and for a leader `/mcp` wouldn't
  serve (no unit), so no token is issued that `/mcp` would reject. Plain-http redirects are allowed only to loopback addresses, on any port, for Claude
  Code.
- **`resource`** (RFC 8707), when sent, must name the `/mcp` endpoint (`Oauth::McpResource`); anything else gets
  `invalid_target`.
- **Tokens:** access tokens last an hour and have the `read` scope, plus `write` if the leader granted it. Refresh tokens rotate on each use and stop
  working after 30 days without use (`OauthAccessToken`). Grants and tokens are stored as SHA-256 digests.
- **Scopes:** `read` is the default. `offline_access` is optional and grants nothing extra; it is there because
  ChatGPT asks for it to get a refresh token, and every client already gets one. The consent screen always lists
  `read`, since every token can read.
- **Write is the leader's choice, not the client's.** `/mcp`'s challenge asks only for `read`, so clients such as
  Claude request `read`. A leader whose role can change something sees a checkbox on the consent screen to also allow
  `write`, ticked when the client asked for it, and the token carries `write` only if it stays ticked
  (`Oauth::AuthorizationsController#granted_scope`). RFC 6749 lets the granted scopes differ from those requested,
  and the token response names them. Refreshing keeps the scopes, so changing a connection's access means
  disconnecting and connecting again.
- **Revoking:** **Settings > Connected Apps** (`Settings::ConnectedAppsController`) lists the clients a leader can
  still reach Edify through (`OauthApplication.connected_for`), and disconnecting one revokes all its tokens and
  codes for that leader, so `/mcp` refuses its next request. The page shows whether each client can write.
- **Leader guide:** the same page shows leaders the MCP endpoint serves how to connect Claude (claude.ai and Claude
  Code, with the `/mcp` URL to copy), what Claude can see, a general pointer to the Handbook's guidance, and
  Claude's "Help improve Claude" setting. A second card covers ChatGPT on the web (plans that allow custom MCP
  servers) and its "Improve the model for everyone" setting. Keep both in step with the tools, the serializers and
  each app's menus.

## Responses

- **Plain JSON, not JSON:API.** Most answers are computed (stale speakers, song tallies), not resources with ids,
  and the clients are the CLI and AI assistants, which read compact JSON best.
- **The top level echoes the parameters used**, defaults included, next to a named collection:
  `{ "months": 12, "group": null, "gender": null, "spoken_before": "2025-11-23", "speakers": [ ... ] }`. A single record is returned
  as its object (`GET /api/v1/meetings/2026-11-08`).
- **snake_case keys, ISO 8601 dates** (`"2026-11-08"`), enum values as their Rails names (`"sacrament_hymn"`).
- **`null`, not a missing key**, when a value is absent, so every object of a kind has the same keys.
- **No internal ids** unless a client needs one to make a follow-up request. Meetings are identified by date.
- **Lists are bounded.** A list takes `limit` (or a date or week range) with a default and a maximum; there is no
  pagination yet.

## Writes

Write endpoints and MCP write tools (#324) all work the same way:

- **They need `write`.** API write actions call `require_write_scope!` (`403 insufficient_scope`). MCP write tools
  check `write_access?` and otherwise answer with `read_only`, a tool error telling the assistant how the leader can
  allow changes; `/mcp` itself still requires only `read`, so read-only connections keep working.
- **They preview by default.** Every write takes `dry_run`, which defaults to `true`; nothing is saved unless the
  request sends `false` (`dry_run?` accepts a JSON boolean or `"true"`/`"false"`, and raises `InvalidRequest`, a
  422 `invalid_request`, for anything else, so a bad value is never read as `false`). MCP write tools take a boolean
  `dry_run` with the same default, and their descriptions tell the assistant to show the leader the preview and
  commit only after the leader confirms.
- **A preview and a commit answer the same shape:**

  ```json
  { "dry_run": true, "changes": [ { "action": "create", "record": "talk", "before": null, "after": { ... } } ],
    "meeting": { ... } }
  ```

  `changes` lists each record that would be (or was) created, updated or destroyed, with its serialized `before` and
  `after` (`null` for a record that doesn't exist on that side). `meeting` is the affected meeting as it would look
  afterwards, or now looks, from `MeetingSerializer`, or `null` when the write deletes it. Both go through serializers, so a write never returns more than
  a read would. A preview answers `200`; a commit answers `201` when it creates a record, otherwise `200`.
- **A preview never saves.** It is computed from unsaved, validated records, not by saving inside a transaction and
  rolling back, so callbacks such as list positioning and notifications never run for it.
- **Repeats are harmless.** A write that would change nothing succeeds with `changes: []`. Creating a meeting is the
  exception: a date that already has one is refused, since a second request, perhaps with another type, is almost
  certainly a mistake. Deleting a meeting is the other: a repeat finds no meeting and is not found, deleting nothing.
- **Committed writes are logged** with the user, the token or OAuth client, the action and the records changed (by
  id), never member data beyond the names in the request.
- **Changes to meetings, talks and songs are kept.** PaperTrail records each in the `versions` table: the old and new
  values, the user, `via` (`web`, `api` or `mcp`) and `client` (the token or OAuth client, as in the log line).
  `Unit#history` finds a ward's. `HistorySweepJob` deletes it after three years. `list_changes` returns it. The API
  and MCP set these for every write; an MCP tool that changes meetings, talks or songs without `Tool.write` must wrap the
  change in `recording_changes`. Bulk updates that skip callbacks, such as linking talks to a member, aren't recorded.
- **What each log line carries.** A `[write]` line has the user, the client, the action and the record's id. An `[mcp]`
  line has the tool, the user, the client and the tool's arguments (`import_meetings` logs only its dates, and
  `get_email_status` leaves out the address). Rails' own "Parameters:" line for `/mcp` shows the JSON-RPC method and
  the tool's name, with `params.arguments` filtered, and `McpController` turns off parameter wrapping so the body
  isn't logged a second time under `mcp`.
- **Parameters aren't logged.** `config/initializers/filter_parameter_logging.rb` filters the parameters that carry
  member information, in the logs and in Scout's error reports. An endpoint that takes such information under a new
  top-level name must add the name there and to `spec/requests/member_information_logging_spec.rb`.
- **Shared pieces:** `ApiWrite::Result` carries a write's answer or refusal (with its code: `invalid_request`,
  `not_found` or `conflict`), `ApiWrite.change` builds each entry in `changes`, `ApiWrite.log` writes the log line,
  and API controllers answer a refusal with `render_refusal`. The write itself lives in one object under `app/utils/` (such as
  `Meetings::Create`) that both the endpoint and the MCP tool call.

## Serializers: what clients may see

Every response object is built by a serializer in `app/serializers/`: a class whose `self.call(record)` returns a
hash, listing each field explicitly. API controllers `render json:` the result, and MCP tools return the same hash,
so both front ends always agree.

- **Allowlist only.** Never `as_json`, `to_json` or `attributes` on a model: a new column would leak.
- **Never** member notes, phone numbers, email addresses, ages, birth years, birthdates, member ids or user records
  (#315). Names, gender, age group (`primary`, `youth`, `adult`), band (`Member#band`: a youth quorum or class,
  `young_adults_18_24`, `young_adults_25_29`, or a decade from `30s` up), a pause on speaking invitations, and the
  history of speaking, praying and music are allowed. A band narrows an adult's age to a decade, which leaders already know of their own
  ward, and no further (#519). The user fields are a meeting's `scheduler`, the leader responsible for finding its
  speakers, a member's `paused_by`, the leader who paused the member's invitations, and a change's `changed_by`, the
  leader who made it: each a name or `null`, never an id or record. Site admins' tools that answer across wards may
  return much less (see "Admin tools").
- The specs in `spec/serializers/` pin each serializer's exact output. Adding a field means changing its
  spec too, deliberately.

## Parameters and errors

- Whole numbers are plain digits only (`integer_param`); `"010"` is 10, and `"0x10"` or `"1_2"` are refused.
- Dates are `YYYY-MM-DD` and must be real dates.
- Enumerated parameters (`group`, `gender`, `song_type`) accept the exact values listed in the error message. `group`
  also takes several values separated by commas (`deacons,gatherers_of_light`), and returns members in any of them.
  `gender` narrows whatever `group` returns, before `limit` applies.
- Every error has one shape, with a stable `code` and a message written for a person:

  ```json
  { "error": { "code": "invalid_request", "message": "months must be a whole number from 1 to 120." } }
  ```

  The statuses and codes, and when each is used, are listed in the API reference's "Errors" table. Add a row there
  before using a new `code`.

  On `/mcp`, token problems get the same HTTP statuses (401 with `WWW-Authenticate`, or 403), while a role without
  access or a bad argument comes back as a tool error (`isError: true`) with a message for the assistant.

  `/mcp` also allows 60 requests a minute per token (`McpController::REQUESTS_PER_MINUTE`). Past that it answers
  `429` with `Retry-After: 60` and a JSON-RPC error, "Too many requests. Wait a minute and try again." The server's
  instructions tell assistants the limit, and how to pace a long run of changes. The JSON API has no limit of its own.

## Adding an endpoint

1. Put the query in a query object under `app/utils/` when it has real logic (`Members::StaleSpeakers`,
   `Songs::RecentlySung`), or in a model scope when it doesn't (`Meeting.occurring_between`). MCP tools reuse it.
2. Add or reuse a serializer in `app/serializers/`, and pin its exact output in a spec in `spec/serializers/`.
3. Authorize with the policy the UI uses for the same data.
4. Write request specs for: a valid token, missing and revoked tokens, each role, another unit's data, an ignored
   `unit_id`, and malformed parameters.
5. Add the matching CLI command in edifyapporg/edify-cli and MCP tool in `app/mcp/edify_mcp/tools/`.
6. Document it for script writers in the [API reference](../docs/connected-apps/api-reference.md), and update
   `settings/_api_capabilities` if it adds something leaders can ask or change.

## Endpoints

The API endpoints, with their roles and parameters, are listed in the API reference's "Endpoints" table. Keep it, the
MCP tools below and the capabilities table on the settings pages (`settings/_api_capabilities`) in step.

MCP tools at `/mcp`, each answering what its endpoint answers, for any leader assigned to a unit.

| Tool | Answers like | Roles |
|---|---|---|
| `list_stale_speakers` | `GET /api/v1/speakers/stale` | bishopric, clerk |
| `list_recent_songs` | `GET /api/v1/songs/recent` | all unit roles |
| `search_hymns` | `GET /api/v1/hymns` | all unit roles |
| `get_meeting` | `GET /api/v1/meetings/:date` | all unit roles |
| `list_meetings` | `GET /api/v1/meetings` | all unit roles |
| `search_members` | `GET /api/v1/members` | bishopric, clerk |
| `pause_invitations` (write) | `POST /api/v1/members/pause` | bishopric |
| `list_talks` | `GET /api/v1/talks` | bishopric, clerk |
| `list_unmatched_speakers` | no endpoint yet | bishopric, clerk |
| `create_meeting` (write) | `POST /api/v1/meetings` | bishopric, clerk, music; bishopric, clerk for `scheduler` |
| `update_meeting` (write) | `PATCH /api/v1/meetings/:date` | bishopric, clerk, music; bishopric, clerk for `scheduler` |
| `delete_meeting` (write, destructive) | `DELETE /api/v1/meetings/:date` | bishopric, clerk |
| `add_talk` (write) | `POST /api/v1/meetings/:date/talks` | bishopric, clerk |
| `update_talk` (write) | `PATCH /api/v1/meetings/:date/talks/:position` | bishopric, clerk |
| `move_talk` (write) | `POST /api/v1/meetings/:date/talks/:position/move` | bishopric, clerk |
| `remove_talk` (write, destructive) | `DELETE /api/v1/meetings/:date/talks/:position` | bishopric, clerk |
| `set_songs` (write, destructive) | `PUT /api/v1/meetings/:date/songs` | bishopric, music |
| `import_meetings` (write) | no endpoint yet | bishopric, clerk, music; bishopric, clerk for talks; bishopric, music for songs |
| `rename_speaker` (write) | no endpoint yet | bishopric, clerk |
| `get_setup_status` | no endpoint yet | bishopric, clerk |
| `plan_meetings` (write) | no endpoint yet | bishopric, clerk, music |
| `list_paused_members` | no endpoint yet | bishopric, clerk |
| `draft_speaker_message` | no endpoint yet | bishopric, clerk |
| `list_changes` | no endpoint yet | bishopric, clerk |
| `list_stale_prayers` | no endpoint yet | bishopric, clerk |
| `list_announcements` | no endpoint yet | site admin only (listed only for admins) |
| `add_announcement` (write) | no endpoint yet | site admin only (listed only for admins) |
| `update_announcement` (write) | no endpoint yet | site admin only (listed only for admins) |
| `delete_announcement` (write, destructive) | no endpoint yet | site admin only (listed only for admins) |
| `list_units` | no endpoint yet | site admin only (listed only for admins) |
| `list_access_requests` | no endpoint yet | site admin only (listed only for admins) |
| `list_import_jobs` | no endpoint yet | site admin only (listed only for admins) |
| `get_system_status` | no endpoint yet | site admin only (listed only for admins) |
| `get_email_status` | no endpoint yet | site admin only (listed only for admins) |

Write tools share `EdifyMcp::Tool.write`, which logs the call, checks the write scope and the role, and parses the date
before running the write. `update_talk` empties a topic or purpose with `""`, while `set_songs` removes a type's songs
with `null`, as the API does. `remove_talk`, `set_songs`, `delete_meeting` and
`delete_announcement`, which can delete, are annotated as destructive so clients can ask before calling them.

`draft_speaker_message` (`Members::MessageDraft`, `SpeakerPolicy#message?`) answers with `SpeakerMessage`'s wording as
`text` and `email`, and sends nothing. The website's version names a youth's or child's parents and depends on who has
a phone number or email. The tool's passes `include_parents: false`, so it reveals neither who is in a household nor
whose contact details Edify has.

`list_changes` (`Meetings::Changes`, `HistoryPolicy#index?`, `ChangeSerializer`) reads the ward's history. It shows only
the details leaders see, never ids, and joins the saves that one action makes. It names a connected app, but not an API
token, whose name its owner wrote privately.

`list_stale_prayers` (`Members::StalePrayers`, `StalePrayerSerializer`) reads the prayers typed on meetings, which aren't
linked to members. `Members::NameMatcher` counts one for a member only when every word of the name fits that member and
no other. Recent names it can't place come back as `unmatched`. Primary children are left out unless `group` asks for
them.

**Admin tools.** `EdifyMcp::Server::ADMIN_TOOLS` are for site admins (`User#admin?`), who still need a unit to use
`/mcp` at all. The server's `tools_list_handler` (`EdifyMcp::Server.tools_for`) adds them to `tools/list` only for an
admin's token, and resolves `tools/call` against the same list, so for anyone else they are not listed and a call is
`Tool not found`. Each also authorizes with its own policy. `add_announcement` (`Announcements::Create`,
`AnnouncementPolicy#create?`) adds an entry to the What's New page, published now, and answers with `changes` and
`announcement` (`AnnouncementSerializer`: type, name, description and `published_at`). An entry named like one already
on the page, ignoring case, is refused, so a repeated call adds nothing.
`list_announcements` (`AnnouncementPolicy#index?`) lists the page's entries newest first, up to `limit` (1-100,
default 20), as `{ "limit": 20, "announcements": [ ... ] }` with the same serializer, so the assistant can check what
is already there before adding one; `add_announcement`'s description tells it to. It lists every entry, though the page
itself hides those more than six months old (`Announcement.current`), so an old one can still be found and corrected.
`update_announcement` (`Announcements::Update`, `AnnouncementPolicy#update?`) and `delete_announcement`
(`Announcements::Destroy`, `AnnouncementPolicy#destroy?`) find an entry by its current `name`, ignoring case, and refuse
a name that no entry has, or that two have because Madmin allows it. An update changes only the fields given
(`new_name`, `announcement_type`, `description`), refuses a `new_name` another entry has, and keeps `published_at`, so
the page isn't marked unread again. Both answer as `add_announcement` does, with `announcement` null after a deletion.

**Admin tools that answer across wards.** Every other tool answers for the token's own ward. A site admin's tool may
answer for every ward, to show which ones need help, under stricter rules:

- It returns only ward names, counts, dates and statuses. The one person it may name is the requester on an access
  request, since a request can't be recognized without one.
- It never returns members' names, talks, notes, contact details or email addresses, or text that could hold them,
  such as an import's `logs` and `error_message`.
- It has its own serializer, never one that leaders' tools use, so a field added for leaders can't reach it.
- It only reads. Before adding one that looks up users' accounts or changes anything in another ward, add a separate
  token scope for admin access, so a site admin chooses which connections get it.
- **The one exception is `get_email_status`**, which looks up a user's account without that scope. It may because it
  only reads, answers only about a whole address the admin already has, one at a time, and says no more than whether
  an account uses the address, when it was made and confirmed, whether its notices are emailed, and what became of
  its email. It can't list or search accounts, and it never says whose the account is. A tool that does any more than
  this needs the scope.

`list_units` (`Units::Overview`, `UnitPolicy#index?`) lists every ward as
`{ "limit": 100, "total": 2, "units": [ ... ] }`, up to `limit` (1-500, default 100), with `total` counting them all.
Each ward (`UnitOverviewSerializer`) has its `name`, `created_on` (when it was set up in Edify, to tell a new ward from
a stuck one), `flags`, `users_by_role` (every role, and `no_role`),
`member_count` (members in the last import, or all of them if there has been none), `last_imported_on`,
`future_meeting_count` and `last_active_on`. The last is the latest of when any of its users viewed the meetings list
and when any of its meetings changed, or null. It is an estimate: sign-ins aren't recorded, views are known only since
December 23, 2026, and a view while impersonating a leader counts. `flags` names what may be wrong: `no_bishopric`, `never_imported` or `nothing_planned`. Wards
with a flag come first, so `limit` cuts off the ones that need help last.

`list_access_requests` (`AccessRequests::Pending`, `AccessRequestPolicy#index?`) lists the requests to join any ward
that have been neither approved nor rejected, as `{ "limit": 100, "total": 1, "access_requests": [ ... ] }`, with
`limit` and `total` as for `list_units`. Each request (`PendingAccessRequestSerializer`) has its `unit_name`,
`requester_name`, `requested_on`, `days_waiting` and `has_approver`: whether the ward has a bishopric user, since only
they are told of a request and can answer it. Requests nobody can answer come first, then the longest waiting.

`list_import_jobs` (`ImportJobPolicy#index_every_unit?`, since `index?` is a ward's own Imports page) lists every ward's
membership imports, newest first, as `{ "outcome": null, "limit": 50, "total": 2, "import_jobs": [ ... ] }`, with
`limit` from 1 to 200. `outcome` narrows them to `failed` or `unfinished` (waiting, running, or stopped partway), and
`total` counts those that match. Each import (`ImportJobOverviewSerializer`) has its `unit_name`, `kind`, `status`,
`row_count`, `succeeded_count`, `failed_count`, `ignored_count`, `created_at`, `started_at` and `elapsed_seconds`. An
import with any row that couldn't be saved is `failed`, though the rest were saved. The reason for a failure is left
out, since it holds the member's details.

`get_system_status` (`SystemStatus`, `SystemStatusPolicy#show?`) reports on Edify itself rather than on wards, as
`{ "recurring_jobs": [ ... ], "queue": { ... }, "notices": [ ... ], "email": { ... },
"sign_ups_without_ward": { ... }, "failed_join_requests": { ... } }`, with times and days in UTC. `SystemStatus`
builds the answer field by field, so it needs no serializer.

- `recurring_jobs`: each job in `config/recurring.yml`, with its `name`, `job_class`, `schedule`, `last_run_at` and
  `last_run_status` (`finished`, `failed` or `unfinished`; both null if no run is on record).
- `queue`: `failed_jobs` (`job_class`, `count` and `last_failed_at`), `overdue_count` (jobs due over an hour ago that
  haven't started) and `worker_last_seen_at`. A failed job's error and arguments are left out, since they can hold
  member data.
- `notices`: for each of the last seven days, today first, its `date` and `counts` by kind, one per recipient. These
  aren't counts of emails, since a user can turn emails off.
- `email`: the mail provider's reports on the email Edify sent (`Analytics::EmailEvent`). `last_event_at` is the latest
  ever, which shows when the reports stopped. `daily_events` has the `date` and `counts` by event for the same seven
  days, and one email can bring several events. `failures` groups those days' `failed` events by `status_code` and
  `reason`, each with its `count` and `last_failed_at`. Addresses, IP addresses and the mail server's replies are left
  out, and a status or reason that isn't a plain code is null (`EmailEvent#status_code` and `#reason_code`).
- `sign_ups_without_ward`: `total` and `last_30_days`, the confirmed users with no ward and no pending request, not
  counting site admins.
- `failed_join_requests`: the last 30 days' requests to join a ward that couldn't be made (`FailedAccessRequest`), as
  `people` and `attempts` by reason (`email_not_on_list`, `ward_has_no_members` and `ward_not_found`). It doesn't say
  who or which ward. Rows are deleted after 90 days.

`get_email_status` (`EmailStatus`, `EmailStatusPolicy#show?`) tells a site admin why someone didn't get an email. It
takes the `email` and answers with `{ "account": { ... }, "limit": 20, "total": 3, "events": [ ... ] }`, with times in
UTC. `EmailStatus` builds the answer field by field, so it needs no serializer. The answer never holds an address, a
name or a ward, and the address isn't logged.

- `account`: null if no account uses the address, or its `created_at`, `status`, `confirmed_at`,
  `confirmation_sent_at` and `notice_emails_on`. `status` is `confirmed`, `unconfirmed`, or `pending_change` for an address that an existing
  account is changing to. `confirmation_sent_at` is null if the last confirmation email went to another address.
  `notice_emails_on` is the user's setting for emailed notices, which confirmation, password reset, welcome and
  security emails ignore.
- `events`: the mail provider's reports for the address (`Analytics::EmailEvent`), newest first, up to `limit` (1-100,
  default 20), with `total` counting them all. Each has its `time`, `event`, `status_code` and `reason`. The mail
  server's reply is left out, since it can quote the recipient. So is any reason that isn't a short code from Mailgun:
  SendGrid's could be the whole reply.
- Edify doesn't store which email an event belongs to, so the assistant matches them by time.

**Planning the coming Sundays.** `plan_meetings` (`Meetings::Plan`) creates a meeting on every Sunday from `from` to
`to` that has none yet, up to 26 Sundays, each of `meeting_type` unless `exceptions` gives that Sunday its own. Edify
infers no types, such as fast Sundays or conferences, so the description tells the assistant to ask the leader which
Sundays differ. The range starts today or later (past meetings go through `import_meetings`), the meetings get no
scheduler, and a Sunday that already has a meeting is skipped, so planning the same range again changes nothing. It
answers like `import_meetings`, with `meetings` and `skipped`, each listing a date and meeting type, and saves every
meeting or none.

**Setup status.** `get_setup_status` (`Units::SetupStatus`) tells an assistant helping a new ward what is still
missing, in counts and dates only: the roster's size, the last membership import and the number of possible duplicate
pairs; the number of meetings, their first and last dates, past sacrament meetings and ward conferences with no talks,
past meetings the ward planned with no songs, and meetings still to come; and the number of unmatched speaker names.
Its description names the steps that happen only on the website (creating the ward, importing the membership,
approving access requests, merging duplicates), so the assistant sends the leader there.

**Unmatched speakers.** A talk links to a member only when its speaker name is the member's name exactly, so history
entered from old programs often links to no one. `list_unmatched_speakers` (`Talks::UnmatchedSpeakers`) lists those
speaker names, with each name's number of talks, first and last dates, and up to three names of members it may mean:
members whose name holds every word of the speaker's name (leaving out titles such as "Bro." and initials), or failing
that, members whose last name is one of those words. It suggests only members the leader may see, and gives nothing
about them but their names. `rename_speaker` (`Talks::RenameSpeaker`) then changes one of those names to another on
every talk that gives it and links to no member; saving links the talks when the new name is a member's. Its
answer lists each talk that changes with its meeting date, and `member_match` for the new name.

**Importing past meetings.** `import_meetings` (`Meetings::Import`) lets a ward new to Edify enter its history: up to
26 past meetings in one call, each with `date`, `meeting_type`, and optionally `talks` (in program order), `songs`
(as `set_songs` takes them) and the contributors `update_meeting` takes (`presider`, `conductor`, `chorister`,
`organist`, `opening_prayer` and `closing_prayer`), as names. It doesn't use `EdifyMcp::Tool.write`, since a batch has no single date and needs the
meeting, talk and song policies, each only for what the batch contains. Its answer differs from other writes,
because it covers many meetings:

```json
{ "dry_run": true, "meetings": [ { "date": "2026-05-10", "changes": [ ... ] } ],
  "skipped": [ { "date": "2026-05-03", "meeting_type": "testimony_meeting" } ] }
```

Each meeting is built in memory and checked before anything is saved, so a preview saves nothing and a commit saves
every meeting or none; a refusal names each meeting that can't be imported and why. A date that already has a meeting
is skipped, so importing the same batch again changes nothing; the description points the assistant at `add_talk`,
`set_songs` and `update_meeting` to fill in a meeting that already exists. Dates must be today or earlier, and imported meetings
have no scheduler. Talks report `member_match` and congregational songs `hymn_match`, as their own writes do. The call
is logged with its dates only, not the whole batch. Old programs hold much more than the import needs, so the tool's
description and the server instructions tell the assistant to take only dates, types, contributors, talks and songs
from them, and to leave out what Edify doesn't store, such as ward business, ordinances and contact details.

**Endpoint behavior** (talks by position with `409 conflict` for a stale speaker, songs by type, hymn lookup, the
scheduler, deleting a meeting, pauses and changing a meeting) is described for clients in the API reference. Where
it lives:

- A general conference takes no talks: `Talk` refuses one placed there, and `Meeting` refuses to become one while it has
  talks. Every other meeting type accepts talks.
- Talk writes: `Talks::Add`, `Talks::Update`, `Talks::Move` and `Talks::Remove`. A change that sets a speaker reports
  `member_match` (`"one"`, `"none"` or `"several"`), a count only, never the members. A name several members share
  links only to the one still in the ward, if just one is (`Member.namesake_match`, the rule the household directory
  follows).
- Song writes: `Songs::Update`. Numbers and congregational titles are looked up in `Edify::Hymns`
  (`lib/edify/db/hymns.txt`). A write keeps a type's existing songs in place, so the same titles in another order
  change nothing; a later version may keep the order given.
- Hymns: `GET /api/v1/hymns` and `search_hymns`. `last_sung` comes from `Songs::LastSung`, matching a stored title
  whatever its capitalization or spacing; a song entered by hand under another spelling isn't matched. `limit` has no
  maximum, an exception to "Lists are bounded": the whole hymnbook is a small response.
- Meetings: `Meetings::Create`, `Meetings::Update` and `Meetings::Destroy`. Choosing a scheduler needs
  `MeetingPolicy#change_scheduler?` (bishopric, clerk), when creating as when changing; a music leader's request that
  gives `scheduler` is `403` and changes nothing. The web app lets every role set contributors,
  but only roles that can hold a writing token (`User#api_write_access?`) can through the API. Deleting needs
  `MeetingPolicy#destroy?` and is refused while the meeting has talks.
- Pauses: `Members::PauseInvitations`, with `MemberPolicy#update?` (bishopric). It is the one write that touches
  member data, so its answer and each change give only the member's name and the pause date in effect.
