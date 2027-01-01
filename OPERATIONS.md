# Operations Runbook

Internal operations notes for running edify in production — a runbook for whoever operates the
infrastructure, **not** end-user documentation.

edify is a single Rails app hosted on a DigitalOcean droplet managed by Hatchbox, fronted by Cloudflare.
Unlike a load-balanced setup, it runs on one app server, as **two processes**: a web process (Puma) and a
worker that runs the background jobs with Solid Queue (see "Background jobs run in a dedicated worker process"
below).

```
Cloudflare  ->  app server (Caddy)  ->  Puma
                                        Solid Queue worker   (a separate process on the same server)
```

The app server is **shared with another Hatchbox app**, so anything that regenerates that server's Caddy
config — a deploy, or a Hatchbox "Update configuration" — affects both apps at once (see "Shared app
droplet" below).

Server hostnames, IPs, and ports are written as placeholders (`<app-host>`, `<port>`) — this file is in a
public repository. Keep it that way. The site's own address is public, so it can be named; `<site>` stands for
it in commands.

---

## Web app on Hatchbox (Caddy → Puma)

The app server runs a **local Caddy** that reverse-proxies to **Puma** on `127.0.0.1:<port>`
(socket-activated). Two Hatchbox behaviors have caused a full outage here; check both whenever the site
404s on every route or the web process won't start.

### The reverse proxy is only generated for a "web role" process

Hatchbox **omits the `reverse_proxy`** from the server's Caddy config — serving `public/` as static files,
so **every route returns 404** — if the app has **no process assigned to the `web` role**. Assign the web
process to the **web role**, not directly to a specific server; a directly-assigned process can be read as
a static site and lose its proxy on the next config regeneration.

Diagnose on the app server:
```bash
curl -s localhost:2019/config/ | jq '[.. | objects | select(.handler? == "reverse_proxy")] | length'
```
`0` means Caddy has no proxy at all (static-only). Puma itself may be fine — confirm by hitting it directly
(bypassing Caddy), with the forwarded-proto header so Rails' `force_ssl` doesn't 301 you:
```bash
curl -sI http://127.0.0.1:<port>/up -H 'Host: <site>' -H 'X-Forwarded-Proto: https'   # 200 => app fine, Caddy is the problem
```
Fix by ensuring a web-role process exists, then redeploy so the config regenerates with the proxy.

### The web process command must bind localhost explicitly

`config/puma.rb` uses `port ENV.fetch("PORT")` with no host, and **Puma 8 defaults that to `tcp://[::]:<port>`**
(all interfaces) when a non-loopback IPv6 interface exists. That default breaks this setup two ways: it
**doesn't match** the `127.0.0.1:<port>` systemd socket (so socket activation can't hand off the fd) and it
**collides** with it → a Puma `EADDRINUSE` crash loop — and it exposes the port on all interfaces. So the
Hatchbox **web process command binds localhost explicitly**:
```
bundle exec puma -C config/puma.rb -b tcp://127.0.0.1:${PORT}
```
Keep the `-b tcp://127.0.0.1:${PORT}` flag. The bare `bundle exec puma -C config/puma.rb` (no `-b`) is the
broken form. Keep socket activation **enabled** — the reverse-proxy detection relies on it; disabling it is
not a valid workaround.

### Verifying the app on the server

```bash
ss -ltn | grep :<port>                                                  # expect 127.0.0.1:<port> (NOT *: or [::]), Recv-Q 0
journalctl --user -u edify-web --since "5 min ago" --no-pager \
  | grep -iE 'Activated|Address already in use'                         # "Activated tcp://127.0.0.1:<port>", no EADDRINUSE
systemctl --user show edify-web -p NRestarts,ActiveState,SubState       # NRestarts stable, active/running
curl -s localhost:2019/config/ | jq '[.. | objects | select(.handler? == "reverse_proxy") | .upstreams]'   # dials 127.0.0.1:<port>
curl -s -o /dev/null -w '%{http_code}\n' https://<site>/                # 200
```
`Activated tcp://127.0.0.1:<port>` confirms socket activation is engaged (Puma reused the systemd socket
fd). From off-box, `curl -m5 http://<app-host>:<port>/` should refuse/time out (`000`) — the app port must
not be internet-reachable.

### Emergency stopgap: hand-load a corrected Caddyfile

If the server's Caddy is stuck without its `reverse_proxy` and you can't wait for a Hatchbox fix, POST a
corrected Caddyfile to the admin API to restore service immediately:
```bash
curl --max-time 15 -s --fail-with-body -X POST -H 'Content-Type: text/caddyfile' \
  localhost:2019/load --data-binary @/path/to/Caddyfile
```
This is a **stopgap** — the next deploy or config update on that box overwrites it — so still fix the root
cause (a missing web-role process, or a bind command without `-b 127.0.0.1`).

---

## Background jobs run in a dedicated worker process

Solid Queue runs as its **own process** — a separate Hatchbox `worker` process with its own
`edify-worker` systemd unit — **not** inside Puma. Running it in-process (`plugin :solid_queue` in
`config/puma.rb`, gated on `SOLID_QUEUE_IN_PUMA`) was tried on Heroku to save a dyno but ran the app out of
memory, so it uses a dedicated worker instead. **Leave `SOLID_QUEUE_IN_PUMA` unset** — don't re-enable the
in-Puma path.

Because the worker is independent of the web process:

- A web restart/redeploy does **not** stop job processing, and a worker restart doesn't affect serving.
- Check it like any other unit: `systemctl --user status edify-worker` and
  `journalctl --user -u edify-worker -f`.

---

## Uptime check

DigitalOcean Uptime requests `https://www.edifyapp.org/up` from four regions and emails an alert when the site is down
from all of them for 2 minutes, then another when it recovers. Manage the check, and who gets the alerts, in the DigitalOcean
account, under Uptime. The check uses the `www` address, because the bare domain only redirects and anything but a
2xx answer counts as down.

When an alert arrives, start with "Web app on Hatchbox" above. A short one during Hatchbox's weekly maintenance window
may only be the server rebooting.

The check doesn't catch:

- **A database outage.** `/up` shows only that the app has booted.
- **Stopped background jobs or email.** The worker is a separate process. A site admin can check both with the
  `get_system_status` MCP tool.
- **The server's own certificate nearing expiry.** Outside requests see Cloudflare's certificate, not Caddy's.
- **A DigitalOcean outage, reliably.** The app and the check are both hosted there.

---

## New hymns check

A GitHub Actions workflow, "New hymns check", reads the Church's Hymns for Home and Church page once a day and opens an
issue when it lists songs that `lib/edify/db/hymns.txt` doesn't have. It can also be run by hand from the Actions tab.

It reports each hymn once, even if the issue is closed without adding it. A failed run means the page couldn't be read or
is missing hymns Edify already has. If that keeps happening, the page has probably changed: update
`lib/edify/new_hymns.rb`, or disable the workflow in the Actions tab.

---

## Support email address

Set `SUPPORT_EMAIL_ADDRESS` in the app's environment to a mailbox someone reads. When a user's email address is
changed, Edify emails the old address, and if the user didn't make the change, that email tells them to write to
this address (a password reset would go to the new address). Without it, the email tells them to ask their
bishopric instead.

---

## Removing a person's name from the history

Edify keeps each change to a meeting, its talks and its songs for three years, with the names of the people taking part,
even after a name is cleared or the meeting is deleted. When someone asks to have their information removed, remove it from the ward's
members, meetings and talks first, since clearing a name records it once more. Then, in the production console:

```ruby
ward = Unit.find_by!(name: "<ward>")
name = "<Last, First>"
history = ward.history.where("strpos(concat(object, object_changes), to_json(?::text)::text) > 0", name)
history.map { [it.created_at, it.item_type, it.event, it.object_changes] } # check these first
history.delete_all # can't be undone
```

This deletes the whole entry for each change that mentions the name. The name must match exactly, so repeat it for other
spellings, such as `First Last`. Copies in database backups last up to 7 days more.

---

## Shared app droplet

The app server also hosts another Hatchbox app. Its Caddy config is generated for **all** apps on the box,
so a Hatchbox **"Update configuration"** or any app's **deploy** regenerates the shared Caddyfile — and the
web-role / reverse-proxy issue above can drop the proxy for **every** app on the server at once (that is how
a prior outage took down both apps simultaneously). After any such action, re-verify the proxy survived:
```bash
curl -s localhost:2019/config/ | jq '[.. | objects | select(.handler? == "reverse_proxy")] | length'   # expect the number of apps on the box
```

---

## Cloudflare & TLS

Cloudflare fronts the site. `config.assume_ssl` and `config.force_ssl` are on, so Rails trusts the
`X-Forwarded-Proto: https` that Caddy sets and won't redirect-loop. Caddy holds the Cloudflare IP ranges as
`trusted_proxies` (so client IPs resolve correctly) and does the **apex → www redirect** in its own config
(`redir` from the bare domain to `www`). If ACME cert renewal ever fails behind Cloudflare (tls-alpn-01
can't negotiate; http-01 gets intercepted), the fix is a Cloudflare Origin CA cert or a DNS-01 challenge.
