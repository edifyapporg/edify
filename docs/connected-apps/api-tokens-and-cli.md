---
title: API tokens and the command-line tool
parent: Connected apps, the API and the CLI
nav_order: 2
---

# API tokens and the command-line tool

If you're comfortable in a terminal, the Edify command-line tool (CLI) answers the same questions and makes the same
changes as a [connected app](../connecting-an-app/#what-an-app-can-do). It, and your own scripts, sign in with an API
token.

## Creating a token

1. Open the account menu (your picture, at the top right) and choose **Settings**, then **API Tokens**.
2. Give the token a name you'll recognize, such as "Laptop CLI".
3. Choose when it expires: 30 days, 90 days, 1 year or never.
4. Choose its access: **Read only**, or **Read and write** to let it make changes. Only the bishopric, clerk and music
   roles can choose read and write.
5. Tick the box confirming you've reviewed the General Handbook's guidance on member privacy and AI tools, and choose
   **Create Token**.
6. Copy the token right away. Edify shows it only once.

{% include screenshot.html src="connected-apps/new-api-token.webp" alt="The New API Token form: a name, Expires after 90 days, Access Read only, the box confirming you've reviewed the General Handbook's guidance, and Create Token." %}

Edify emails you whenever a token is created on your account, so you'd know if someone else did it.

Treat a token like a password: anyone who has it can use Edify as you. To stop a token working, choose **Revoke** beside
it under **Your API Tokens**.

{% include screenshot.html src="connected-apps/api-tokens.webp" alt="Your API Tokens: a read-and-write Laptop CLI token that expires in June and a read-only Hymn report script token that never expires, each with when it was created and last used, and a Revoke button." %}

## The command-line tool

The CLI needs Ruby 4.0 or newer. Install it, then log in and paste your token when asked:

```
gem install edify-cli
edify login
```

Then, for example:

```
edify meetings list
edify speakers stale --months 12
edify songs set --meeting 2027-01-03 --opening 2
edify songs set --meeting 2027-01-03 --opening 2 --commit
```

A command that changes something shows a preview first, and saves only when you run it again with `--commit`.

The [CLI's guide](https://github.com/edifyapporg/edify-cli#readme) covers every command. To stop using a token on a
computer, run `edify logout`, then revoke the token in Edify. Logging out alone doesn't revoke it.

## Your own scripts

A token also works with Edify's JSON API. The
[API reference](../api-reference/) lists its endpoints, parameters and
errors.
