---
title: API reference
parent: Connected apps, the API and the CLI
nav_order: 3
---

# API reference

Edify's JSON API lets your own scripts do what the [command-line tool](../api-tokens-and-cli/#the-command-line-tool)
does. This page is for people comfortable writing code. If you just want answers, a
[connected app](../connecting-an-app/) or the command-line tool is easier.

{: .important }
The API sees only what your role can see in Edify, for your own ward, and never members' phone numbers, email
addresses, notes, birth years or ages. Before you write a script, review the Church's guidance on member privacy and
the use of AI tools in the [General Handbook](https://www.churchofjesuschrist.org/study/manual/general-handbook).

## Authentication

Every request goes to `https://www.edifyapp.org/api/v1` and carries an
[API token](../api-tokens-and-cli/#creating-a-token):

```
curl -H "Authorization: Bearer edify_..." https://www.edifyapp.org/api/v1/meetings
```

The token decides whose ward and which role. No request names a ward. Every token can read. A request that changes
something also needs a token with **Read and write** access, and a role that can make that change in Edify.

## Responses

Answers are plain JSON:

- The top level repeats the parameters used, defaults included, next to the results:
  `{ "months": 12, "group": null, "gender": null, "spoken_before": "2025-12-28", "speakers": [ ... ] }`.
  A single meeting is returned as its own object.
- Keys are `snake_case`. Dates are `YYYY-MM-DD`. Values such as meeting and song types are written as in this page,
  such as `sacrament_meeting` and `opening_hymn`.
- A missing value is `null`, never a missing key.
- Meetings are identified by date, and talks by their position in the program. The API returns no ids.
- Lists are limited by `limit`, or by a date or week range, each with a default and a maximum. There are no pages.

## Changes

Every request that changes something works the same way.

**It previews unless you say otherwise.** Each takes `dry_run`, which is `true` unless the request sends `false`.
A preview saves nothing, and answers exactly what the change would do. Send the same request with `"dry_run": false`
to save it.

**Send the parameters as a JSON body**, with `Content-Type: application/json`:

```
curl -X PUT https://www.edifyapp.org/api/v1/meetings/2027-01-03/songs \
  -H "Authorization: Bearer edify_..." -H "Content-Type: application/json" \
  -d '{ "songs": { "opening_hymn": 2 }, "dry_run": false }'
```

**A preview and a saved change answer the same way:**

```json
{ "dry_run": true,
  "changes": [ { "action": "create", "record": "talk", "before": null, "after": { ... } } ],
  "meeting": { ... } }
```

`changes` lists each record that would be (or was) created, updated or destroyed, with how it looked `before` and
`after` (`null` for a record that doesn't exist on that side). `meeting` is the meeting as it would look afterwards,
or now looks, or `null` when the change deletes it. A preview answers `200`. A saved change answers `201` when it
creates something, otherwise `200`.

**Repeating a change is harmless.** A change that would change nothing succeeds with `"changes": []`. Two
exceptions: creating a meeting on a date that already has one is refused, and deleting a meeting that's already gone
is `404`.

## Errors

Every error has the same shape, with a stable `code` and a message written for a person:

```json
{ "error": { "code": "invalid_request", "message": "months must be a whole number from 1 to 120." } }
```

| Status | `code` | When |
|:--|:--|:--|
| 401 | `invalid_token` | No token, or an unknown, revoked or expired one |
| 403 | `insufficient_scope` | The token can't make changes, and the request needs to |
| 403 | `no_unit` | Your account isn't in a ward |
| 403 | `forbidden` | Your role can't see or change this |
| 404 | `not_found` | No such meeting, talk, member or endpoint |
| 409 | `conflict` | The talk at that position has a different speaker now. The error also gives `talk`, the talk there now |
| 422 | `invalid_request` | A parameter is malformed or out of range, or the change is refused (such as a date that already has a meeting) |

Parameters follow a few rules:

- Whole numbers are plain digits: `"010"` is 10, and `"0x10"` is refused.
- Dates are `YYYY-MM-DD` and must be real dates.
- Parameters with a fixed set of values (`group`, `gender`, `song_type`) take exactly the values the error message
  lists. `group` also takes several, separated by commas.

## Endpoints

Each endpoint lists the roles that can use it, and its parameters with their limits and defaults in parentheses.

| Endpoint | Roles | Parameters |
|:--|:--|:--|
| `GET /speakers/stale` | bishopric, clerk | `months` (1–120, 12), `limit` (1–200, 25), `group` (age groups or bands, comma-separated), `gender` (`male` or `female`) |
| `GET /songs/recent` | every role | `weeks` (1–104, 12), `limit` (1–200, 50), `song_type` |
| `GET /hymns` | every role | `q` (a hymn number, or words in the title), `limit` (at least 1, 50) |
| `GET /meetings` | every role | `from` (today), `to` (84 days after `from`; at most 366 days in all) |
| `GET /meetings/:date` | every role | |
| `POST /meetings` | bishopric, clerk, music | `date` and `meeting_type` (required), `scheduler`, `dry_run` |
| `PATCH /meetings/:date` | bishopric, clerk, music | any of `meeting_type`, `scheduler`, `presider`, `conductor`, `chorister`, `organist`, `opening_prayer`, `closing_prayer`; `dry_run` |
| `DELETE /meetings/:date` | bishopric, clerk | `dry_run` |
| `POST /meetings/:date/talks` | bishopric, clerk | `speaker` (required), `topic`, `purpose`, `dry_run` |
| `PATCH /meetings/:date/talks/:position` | bishopric, clerk | `speaker` (required), `new_speaker`, `topic`, `purpose`, `dry_run` |
| `POST /meetings/:date/talks/:position/move` | bishopric, clerk | `speaker` (required), `new_position`, `new_date`, `dry_run` |
| `DELETE /meetings/:date/talks/:position` | bishopric, clerk | `speaker` (required), `dry_run` |
| `PUT /meetings/:date/songs` | bishopric, music | `songs` (required), `dry_run` |
| `GET /members` | bishopric, clerk | `q` (2–100 characters; every word must be in the name), `limit` (1–100, 25) |
| `POST /members/pause` | bishopric | `member` (required), `paused_until` (required), `dry_run` |
| `GET /talks` | bishopric, clerk | `speaker` (every word in the name), `purpose`, `from`, `to`, `limit` (1–200, 50) |

Only the bishopric and clerks can give `scheduler`. For other roles, a request that gives it is refused with `403`.

### Stale speakers

`GET /speakers/stale` lists members who haven't spoken in `months`, longest-waiting first. Members already scheduled
to speak, and members whose invitations are paused, are left out. Each gives `name`, `gender`, `group`, `band` and
`last_talk_date`.

`group` takes an age group (`primary`, `youth`, `adult`), a quorum or class (`deacons`, `teachers`, `priests`,
`builders_of_faith`, `messengers_of_hope`, `gatherers_of_light`), young adults (`young_adults_18_24`,
`young_adults_25_29`, or `young_adults` for both), or a decade from `30s` up, such as `70s`. `gender` narrows whatever
`group` returns before `limit` applies.

### Meetings

`GET /meetings` gives each meeting's `date`, `meeting_type`, `scheduler`, `speakers` and `songs`. `GET /meetings/:date`
gives one meeting in full: its contributors, its talks in order, each with its `position`, and its songs in program
order.

Meeting types are `sacrament_meeting`, `testimony_meeting`, `ward_conference`, `stake_conference`,
`general_conference`, `primary_program` and `musical_testimony`.

**The scheduler** is the member of the bishopric who finds the meeting's speakers. `scheduler` takes `"me"`,
`"unassigned"`, or a bishopric member's name. Left out when creating a meeting, it's you if you're in the bishopric,
and otherwise unassigned.

**Changing a meeting** changes only what you send. `null` or `""` clears a contributor. The date can't change.
A meeting with talks can't become a `general_conference`: move or remove the talks first.

**Deleting a meeting** deletes its songs too. A meeting with talks can't be deleted: remove the talks first.

### Talks

A talk is found by its `position` in the program, as `GET /meetings/:date` lists it. Positions shift when talks move,
so changing, moving or removing a talk also takes `speaker`, the name of its current speaker. If someone else is in
that position now, the request is refused with `409 conflict`, so a script working from an old copy of the program
never changes the wrong talk.

A `general_conference` takes no talks, so adding or moving one there is refused.

- **Adding** puts the talk at the end of the program. Adding a speaker who's already on the meeting changes nothing.
- **Changing** sets only what you send. `null` or `""` empties a topic or purpose.
- **Moving** with `new_position` reorders the program. With `new_date`, the talk moves to that date's meeting, at
  `new_position` or at the end. The meeting must exist, and a speaker who already has a talk there is refused.
- **Removing** moves the later talks up one place.

Write speaker names as "Last, First". A change that sets a speaker reports `member_match`: whether the name matches
`"one"` of your members, `"none"` or `"several"`. A talk counts toward a member's speaking history only when it matches
one.

### Songs

`songs` is an object of song types, each with a hymn number, a title, a list of them, or `null`:

```json
{ "songs": { "opening_hymn": 2, "sacrament_hymn": "As Now We Take the Sacrament", "prelude": ["#1007", "#85"], "postlude": null } }
```

The types are `opening_hymn`, `sacrament_hymn`, `congregational_hymn`, `musical_number`, `closing_hymn`, `prelude`
and `postlude`.

- A number is looked up in the hymnbook and saved with its title, such as "The Spirit of God #2". A number that isn't
  a hymn is refused.
- For the four congregational types, a hymn's full title is matched the same way, and the change reports
  `hymn_match`: `"one"`, `"none"` (saved as you wrote it) or `"several"`. Titles of musical numbers, preludes and
  postludes are saved as you wrote them.
- A list gives several songs of that type, in program order.
- `null` or `[]` removes that type's songs.
- Each type you send replaces that type's songs. Types you leave out stay as they are.

`GET /songs/recent` counts the hymns sung in the last `weeks`, most sung first, not counting preludes and postludes.
Each gives `title`, `times_sung`, `last_sung` and `song_types`.
`GET /hymns` looks up the hymnbook: a number finds that hymn, and words find the hymns with every word in the title.
Each hymn gives `number`, `title`, `song_title` (the title as Edify saves it) and `last_sung`, the last time your ward
sang it. Some titles have more than one number, so check the number before using it.

### Members

`GET /members` finds members by name, with their `gender`, `group`, `band` and any pause:
`paused_until` (its last day), `paused_on` and `paused_by` (the name of the leader who set it). All three are `null`
when there's no pause.

`POST /members/pause` pauses a member's invitations, as the
[Pause Invitations](../../members/member-page/#pausing-invitations) buttons do. `member` is the name as
`GET /members` gives it. `paused_until` is the last day of the pause, at most two years ahead, or `null` to end it.

### Talks list

`GET /talks` lists talks by speaker, purpose or date range, each with its meeting's date, `speaker`, `purpose` and
`topic`.

## Being careful with changes

A script that makes many changes should preview a few first and check them, and pause briefly between requests.
