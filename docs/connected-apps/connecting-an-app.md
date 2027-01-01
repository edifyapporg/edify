---
title: Connecting an app
parent: Connected apps, the API and the CLI
nav_order: 1
---

# Connecting an app

Edify works with AI assistants that support MCP (the Model Context Protocol), an open standard for connecting
assistants to other services. Claude and ChatGPT both do. Once connected, you can ask things like:

- "Who hasn't spoken in the last year?"
- "Which youth haven't spoken since last spring?"
- "Which hymns have we sung most in the last two months?"
- "Add Sister Doe as a speaker next Sunday."
- "Make the opening hymn #2."
- "Set up meetings for the next three months. The first Sunday of each month is fast Sunday."

Anyone in a ward can connect an app. Each app you connect works as you.

## The server URL

Every app asks for Edify's server URL. It's also on the **Connected Apps** page in Edify, ready to copy:

```
https://www.edifyapp.org/mcp
```

## Connecting Claude

**Claude on the web, desktop and mobile:**

1. In Claude on the web or the desktop app, open **Customize > Connectors** and add a custom connector.
2. Name it **Edify** and enter the [server URL](#the-server-url).
3. Choose **Connect**, sign in to Edify if asked, and [allow it](#allowing-access).
4. In a conversation, turn Edify on from the **+** menu.

Once connected, Edify also works in the Claude mobile app. On a Claude Team or Enterprise plan, an organization owner
may need to add the connector first.

**Claude Code:** run this in a terminal, then choose Edify under `/mcp` in Claude Code to sign in:

```
claude mcp add --transport http edify https://www.edifyapp.org/mcp
```

## Connecting ChatGPT

ChatGPT connects on the web, on plans that allow custom MCP servers. If you don't see the option, your plan doesn't
include it.

1. In ChatGPT on the web, open **Plugins**, select **+**, then **Add custom MCP server**.
2. Name it **Edify** and enter the [server URL](#the-server-url).
3. Choose **OAuth** for authentication, review the warning, and select **Create as a plugin**.
4. Install it, sign in to Edify if asked, and [allow it](#allowing-access).

## Other apps

Any assistant that supports MCP servers with OAuth sign-in can connect the same way: give it the
[server URL](#the-server-url), sign in to Edify, and allow it. Apps change their menus often, so if a step above no
longer matches, look in the app's help for adding a custom MCP server or connector.

## Allowing access

When an app connects, Edify asks whether to let it in. The page names the app and says what it will be able to do.

{% include screenshot.html src="connected-apps/allow-access.webp" alt="Connect Claude to Edify? The page names the bishop and ward, says Claude will see the ward's members, talks, meetings and songs, warns not to allow a link someone else sent, and has a ticked box to also let it make changes, with Allow and Deny buttons." %}

- **Allow** lets it read your ward's information, as your role allows.
- To let it make changes too, tick **Also let it add, change and remove…** before choosing **Allow**. Leave it unticked
  to keep the app read-only. Only the bishopric, clerk and music roles see this box.
- **Deny** turns it away.

Only allow an app if you started connecting it yourself, just now. If someone sends you a link to this page, choose
**Deny**: allowing it could connect the sender's account to your ward's information.

Edify emails you whenever an app is connected to your account, so you'd know if someone else did it.

## What an app can do

An app can do only what your role can do in Edify, and changes only if you allowed them:

| Ask or change | Roles |
|:--|:--|
| Meetings in a date range, and one meeting's program | Every role |
| Hymns sung recently, and how often | Every role |
| Look up hymns by title or number, with when each was last sung | Every role |
| Members who haven't spoken recently | Bishopric, clerk |
| Search members by name, see past talks, and see whether invitations are paused | Bishopric, clerk |
| Create a meeting | Bishopric, clerk, music |
| Change a meeting's type, and who presides, conducts, leads the music and prays | Bishopric, clerk, music |
| Choose a meeting's scheduler | Bishopric, clerk |
| Delete a meeting that has no talks | Bishopric, clerk |
| Set or clear a meeting's songs | Bishopric, music |
| Add, change, reorder and remove talks, or move a talk to another meeting | Bishopric, clerk |
| Pause or resume a member's speaking invitations | Bishopric |

Edify asks the app to show you each change and wait for your OK before saving it. Read what it proposes before you
agree.

Bishopric and clerk users can also have an app:

- [enter many past meetings at once](../../getting-started/entering-past-meetings/#adding-many-meetings-at-once-with-an-app)
  from old programs or spreadsheets
- write an invitation, preparation guidance or a reminder to a speaker in
  [Edify's wording](../../notifications/speaker-messages/), for you to send yourself
- see who hasn't given an opening or closing prayer lately, as in "Which young women haven't prayed this year?"
  (Primary children are left out unless you ask for them)
- see what has changed in your meetings, talks and songs, when, and who changed it, as in "What changed since Sunday?"
- list the members whose speaking invitations are paused, and until when
- [find talks that aren't linked to a member](../../members/speaking-history/) and fix their names in a batch

## Turning off model training

Some assistants may use your conversations to improve their models unless you turn that off:

- **Claude** (Free, Pro and Max plans): turn off **Help improve Claude** under **Settings > Privacy** in Claude.
- **ChatGPT** (Free, Plus and Pro plans): turn off **Improve the model for everyone** under **Settings > Data controls**
  in ChatGPT.

## Disconnecting an app

1. Open the account menu (your picture, at the top right) and choose **Settings**, then **Connected Apps**.
2. Choose **Disconnect** beside the app.

It loses access at once, and has to ask you again to reconnect. The list also shows each app's access (read only, or
read and write) and when it last connected.

{% include screenshot.html src="connected-apps/connected-apps.webp" alt="Settings, open at Connected Apps: guides to connect Claude and ChatGPT, then a table of the two connected apps, ChatGPT read only and Claude read and write, with where each is from, when it last connected, and a Disconnect button." %}

An app that goes unused for 30 days loses its access on its own. Connect it again the same way you did the first time.
