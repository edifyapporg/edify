# Edify API conventions

Edify's JSON API (`/api/v1`) and MCP endpoint (`/mcp`) let the [edify CLI](https://github.com/edifyapporg/edify-cli)
and AI assistants answer leaders' questions (#315). Follow these conventions for every endpoint and MCP tool, so
clients can rely on one shape and reviewers have something to check against.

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
- **What each log line carries.** A `[write]` line has the user, the client, the action and the record's id. An `[mcp]`
  line has the tool, the user, the client and the tool's arguments (`import_meetings` logs only its dates). Rails' own
  "Parameters:" line for `/mcp` shows the JSON-RPC method and the tool's name, with `params.arguments` filtered, and
  `McpController` turns off parameter wrapping so the body isn't logged a second time under `mcp`.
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
  `young_adults_18_24`, `young_adults_25_29`, or a decade from `30s` up), a pause on speaking invitations, and speaking
  and music history are allowed. A band narrows an adult's age to a decade, which leaders already know of their own
  ward, and no further (#519). The user fields are a meeting's `scheduler`, the leader responsible for finding its
  speakers, and a member's `paused_by`, the leader who paused the member's invitations: each a name or `null`, never
  an id or record. Site admins' tools that answer across wards may return much less (see "Admin tools").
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

  | Status | `code` | When |
  |---|---|---|
  | 401 | `invalid_token` | No token, or an unknown, revoked or expired one (with `WWW-Authenticate: Bearer`) |
  | 403 | `insufficient_scope`, `no_unit`, `forbidden` | Token lacks the scope (`read`, or `write` for a write), user has no unit, or role lacks access |
  | 404 | `not_found` | No such record or endpoint |
  | 409 | `conflict` | A write named a talk's speaker, but a different talk is now in that position. The error also carries `talk`, the talk there now |
  | 422 | `invalid_request` | A parameter is malformed or out of range, or a write is refused (such as a date that already has a meeting) |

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

## Endpoints

| Endpoint | Roles | Parameters |
|---|---|---|
| `GET /api/v1/speakers/stale` | bishopric, clerk | `months` (1-120, 12), `limit` (1-200, 25), `group` (age groups or bands, comma-separated), `gender` (`male` or `female`) |
| `GET /api/v1/songs/recent` | all unit roles | `weeks` (1-104, 12), `limit` (1-200, 50), `song_type` |
| `GET /api/v1/hymns` | all unit roles | `q` (1-100 characters; a hymn number, or words that must all appear in the title), `limit` (at least 1, 50, no maximum) |
| `GET /api/v1/meetings` | all unit roles | `from` (today), `to` (`from` + 84 days, span at most 366) |
| `GET /api/v1/meetings/:date` | all unit roles | the meeting's date, `YYYY-MM-DD` |
| `POST /api/v1/meetings/:date/talks` (write) | bishopric, clerk | `speaker` (required), `topic`, `purpose`, `dry_run` (`true`) |
| `PATCH /api/v1/meetings/:date/talks/:position` (write) | bishopric, clerk | `speaker` (the current one, required), `new_speaker`, `topic`, `purpose`, `dry_run` (`true`) |
| `POST /api/v1/meetings/:date/talks/:position/move` (write) | bishopric, clerk | `speaker` (the current one, required), `new_position` (1 to the number of talks; required unless `new_date` is given), `new_date` (another meeting's date), `dry_run` (`true`) |
| `DELETE /api/v1/meetings/:date/talks/:position` (write) | bishopric, clerk | `speaker` (the current one, required), `dry_run` (`true`) |
| `PUT /api/v1/meetings/:date/songs` (write) | bishopric, music | `songs` (required: an object of song type to hymn number, title, a list of them, or `null`), `dry_run` (`true`) |
| `POST /api/v1/meetings` (write) | bishopric, clerk, music; bishopric, clerk for `scheduler` | `date` and `meeting_type` (required, no default), `scheduler` (see below), `dry_run` (`true`) |
| `PATCH /api/v1/meetings/:date` (write) | bishopric, clerk, music; bishopric, clerk for `scheduler` | any of `meeting_type`, `scheduler`, `presider`, `conductor`, `chorister`, `organist`, `opening_prayer`, `closing_prayer` (`null` or `""` clears a contributor), `dry_run` (`true`) |
| `DELETE /api/v1/meetings/:date` (write) | bishopric, clerk | `dry_run` (`true`) |
| `GET /api/v1/members` | bishopric, clerk | `q` (2-100 characters; every word must appear in the name), `limit` (1-100, 25) |
| `POST /api/v1/members/pause` (write) | bishopric | `member` (the name, required), `paused_until` (required: a date after today and at most two years ahead, or `null` to end the pause), `dry_run` (`true`) |
| `GET /api/v1/talks` | bishopric, clerk | `speaker` (every word in the name), `purpose` (contains), `from`, `to`, `limit` (1-200, 50) |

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
| `list_announcements` | no endpoint yet | site admin only (listed only for admins) |
| `add_announcement` (write) | no endpoint yet | site admin only (listed only for admins) |
| `list_units` | no endpoint yet | site admin only (listed only for admins) |
| `list_access_requests` | no endpoint yet | site admin only (listed only for admins) |
| `list_import_jobs` | no endpoint yet | site admin only (listed only for admins) |

Write tools share `EdifyMcp::Tool.write`, which logs the call, checks the write scope and the role, and parses the date
before running the write. `update_talk` empties a topic or purpose with `""`, while `set_songs` removes a type's songs
with `null`, as the API does. `remove_talk`, `set_songs` and `delete_meeting`, which can delete, are annotated as
destructive so clients can ask before calling them.

**Admin tools.** `EdifyMcp::Server::ADMIN_TOOLS` are for site admins (`User#admin?`), who still need a unit to use
`/mcp` at all. The server's `tools_list_handler` (`EdifyMcp::Server.tools_for`) adds them to `tools/list` only for an
admin's token, and resolves `tools/call` against the same list, so for anyone else they are not listed and a call is
`Tool not found`. Each also authorizes with its own policy. `add_announcement` (`Announcements::Create`,
`AnnouncementPolicy#create?`) adds an entry to the What's New page, published now, and answers with `changes` and
`announcement` (`AnnouncementSerializer`: type, name, description and `published_at`). An entry named like one already
on the page, ignoring case, is refused, so a repeated call adds nothing.
`list_announcements` (`AnnouncementPolicy#index?`) lists the page's entries newest first, up to `limit` (1-100,
default 20), as `{ "limit": 20, "announcements": [ ... ] }` with the same serializer, so the assistant can check what
is already there before adding one; `add_announcement`'s description tells it to.

**Admin tools that answer across wards.** Every other tool answers for the token's own ward. A site admin's tool may
answer for every ward, to show which ones need help, under stricter rules:

- It returns only ward names, counts, dates and statuses. The one person it may name is the requester on an access
  request, since a request can't be recognized without one.
- It never returns members' names, talks, notes, contact details or email addresses, or text that could hold them,
  such as an import's `logs` and `error_message`.
- It has its own serializer, never one that leaders' tools use, so a field added for leaders can't reach it.
- It only reads. Before adding one that looks up users' accounts or changes anything in another ward, add a separate
  token scope for admin access, so a site admin chooses which connections get it.

`list_units` (`Units::Overview`, `UnitPolicy#index?`) lists every ward as
`{ "limit": 100, "total": 2, "units": [ ... ] }`, up to `limit` (1-500, default 100), with `total` counting them all.
Each ward (`UnitOverviewSerializer`) has its `name`, `created_on` (when it was set up in Edify, to tell a new ward from
a stuck one), `flags`, `users_by_role` (every role, and `no_role`),
`member_count` (members in the last import, or all of them if there has been none), `last_imported_on` and
`future_meeting_count`. `flags` names what may be wrong: `no_bishopric`, `never_imported` or `nothing_planned`. Wards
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

**Talks** are found by their position in the program, as `GET /api/v1/meetings/:date` lists them, since the API
returns no ids. Positions shift when a talk is moved or removed, so changing, moving or removing a talk also needs `speaker`, the name
of its current speaker (ignoring case and extra spaces); a different speaker there means the client's view is stale,
and the write is refused with `409 conflict`. A date with no meeting is `404`, since a talk can't create a meeting
(it needs a type), and so is a position with no talk.

- Adding puts the talk at the end of the program. Adding a speaker already on the meeting changes nothing.
- Updating changes only the fields given; `null` (or an empty string) empties a topic or purpose.
- Moving puts the talk at `new_position`, and the talks in between shift one place to make room, as dragging a talk
  on the meeting page does. The answer's `meeting`, in a preview too, shows the new order. Moving a talk to where it
  already is changes nothing. With `new_date` the talk moves to that date's meeting, with its speaker, topic and
  purpose, at `new_position` (from 1 to one past the talks there) or at the end: the old program closes the gap, in
  the same transaction, so a move is never half done. The meeting must exist (`404` otherwise), and a speaker who
  already has a talk there is refused. The answer's `meeting` is the one the talk ends up in, and the change's
  `before` and `after` give the talk's `date`. The member link follows, since it comes from the speaker's name.
- Removing moves the later talks up one place, and the answer's `meeting` shows the new order. A repeated removal
  finds a different speaker or no talk in that position, so it never removes a second talk.
- A change that sets a speaker reports `member_match`: whether the name matches `"one"` of the unit's members,
  `"none"` or `"several"`, as the talk will be linked when saved. It reports only the count, never the members. A
  name several members share links only to the one still in the ward, if just one is (`Member.namesake_match`, the
  rule the household directory follows); otherwise the talk stays unlinked.

**Songs** are set by type: `songs` is an object such as `{ "opening_hymn": 2, "prelude": null }`, naming any of
`opening_hymn`, `sacrament_hymn`, `congregational_hymn`, `musical_number`, `closing_hymn`, `prelude` and `postlude`;
any other key is refused. A hymn number (a JSON number, or a string of digits with or without a leading `#`) is looked
up in `Edify::Hymns` and stored as the song form stores it ("The Spirit of God #2"), and a number that isn't a hymn is
refused. In the congregational
types (`opening_hymn`, `sacrament_hymn`, `congregational_hymn`, `closing_hymn`), a title that is the whole title of
exactly one hymn, ignoring case and punctuation and with or without its number, is stored the same way ("how firm a
foundation" becomes "How Firm a Foundation #85"), and each change that creates or retitles a song there reports
`hymn_match`: `"one"`, `"none"` (stored as given) or `"several"` (stored as given, since hymns share the title). A
title of a `musical_number`, `prelude` or `postlude` is always stored as given, with no `hymn_match`: those are often
arrangements or not hymns, and an arrangement isn't the printed hymn its number names. A list of numbers and titles gives several songs of
that type, such as two preludes. Give a list in program order. Songs of one type list in the order they were added, and a
write keeps the songs it already has in place, so the same titles in another order change nothing; a later version
may keep the order given. `null` (or
`[]`) removes that type's songs. A value replaces every song of its type, keeping songs whose titles it names and retitling or removing the rest,
and types left out stay as they are; setting what is already there changes nothing. A date with no meeting is `404`. A
commit makes every change or none.

**Hymns** come from the hymnbook in `lib/edify/db/hymns.txt` (`Edify::Hymns`), in number order, each with its
`number`, `title` and `song_title`, the title as the song form and a song write store it ("How Firm a Foundation #85"),
and `last_sung`, the date of the unit's last meeting up to today that sang it, or `null` if none did. As for recent
songs, prelude and postlude don't count, and a stored title matches `song_title` whatever its capitalization or
spacing; a song entered by hand under another spelling isn't matched.
A `q` of digits, with or without `#`, finds the hymn with that number; any other `q` finds the hymns whose title
contains every word of it, ignoring case and punctuation. A `q` ending in a number, as Edify stores a hymn's title
("Come, Follow Me #116"), finds that hymn only if its title also has the words, so a title from a meeting or a list
of recent songs can be looked up as it is. Without `q`, every hymn is listed up to `limit`. `limit` has no maximum, an exception to
"Lists are bounded": the hymnbook is a few hundred short rows, so even all of it is a small response. Some titles
have more than one number ("An Angel from on High" is 13 and 328), so a client should confirm the number it means.

**Deleting a meeting** deletes its songs too, and `changes` lists the meeting and each song. As in the web app, a
meeting with talks can't be deleted (`422`, saying how many talks it has): remove its talks first. A date with no
meeting is `404`. The bishopric and clerks can delete a meeting (`MeetingPolicy#destroy?`), in the web app as through
the API; music leaders can create one but not delete it.

**A meeting's scheduler** is the bishopric member who finds its speakers and is reminded when it is short of them.
`scheduler` takes `"me"`, `"unassigned"`, or a bishopric member's name (exact, ignoring case); a name matching no one,
or more than one, is refused with the names that would work. Left out, it is the caller when in the bishopric,
otherwise unassigned, as in the web form. Only the bishopric can be named, since speaker reminders go only to them.
Only the bishopric and clerks can choose a scheduler (`MeetingPolicy#change_scheduler?`), when creating a meeting as
when changing one, in the web app as through the API; a music leader's request that gives `scheduler` is `403`.

**Pausing invitations** (`POST /api/v1/members/pause`, `pause_invitations`) does what the Pause Invitations buttons on a
member's page do: the member is left out of the stale speakers list until the pause ends. The member is named exactly
as `search_members` gives the name (ignoring case); a name matching no member is `404`, and one matching several is
refused. `paused_until` is the last day of the pause, or `null` to end it. As in the web app it needs
`MemberPolicy#update?` (bishopric). The answer's `pause` and each change give only the member's name and the pause date
in effect (`null` when none): this is the one write that touches member data, and it returns nothing else about the
member.

**A member's pause** shows in `search_members` and `GET /api/v1/members`. While a pause is in effect, each member gives
`paused_until` (its last day), `paused_on` (when it was set) and `paused_by` (the name of the leader who set it, or
`null` if that account is gone); otherwise all three are `null`, including once a pause has ended. A paused member is
left out of the stale speakers list.

**Changing a meeting** (`PATCH /api/v1/meetings/:date`, `update_meeting`) changes only the fields given: its type, its
scheduler (as above, except that leaving it out keeps the current one), and its contributors by name. `null` or `""`
clears a contributor. It needs `MeetingPolicy#update?` (bishopric, clerk, music), and changing the scheduler also needs
`MeetingPolicy#change_scheduler?` (bishopric, clerk), as above; a music leader's request that names a scheduler changes
nothing. The web app also lets other roles set
the contributors, but those roles can't hold a token that writes. The date can't change. A request that changes
nothing succeeds with an empty `changes`.
