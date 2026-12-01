# Report relay

The launcher's session reports go to a small relay, and the relay forwards them to the developer's Discord
channel. The Discord webhook is a secret of the relay's host: it is not in the launcher or in this repository.
Discord deletes webhooks it finds in public code, and anyone who can read one can post to or wipe the channel.

## Running it on a home server ([relay.py](relay.py), what the launcher uses)

`relay.py` is the same relay in Python with nothing to install. On the server: the webhook in an env file
only the service's user can read, and a user service that runs it:

```
# relay.env (chmod 600)
DISCORD_WEBHOOK=https://discord.com/api/webhooks/...
RELAY_PORT=30480
RELAY_BIND=0.0.0.0
```

```
systemctl --user daemon-reload && systemctl --user enable --now victory-report-relay
curl http://127.0.0.1:30480/        # VIctory report relay: up
```

Publish it through a Cloudflare tunnel (a public hostname to `http://<server>:30480`), and put that address
with `/report` on the end into `launcher/lib/Switches.ps1` (`reports.relay`).

## Or as a Cloudflare Worker ([worker.js](worker.js); free Cloudflare account, about 5 minutes)

1. Sign in at dash.cloudflare.com (a free account is enough).
2. **Workers & Pages** > **Create** > **Create Worker**. Name it `victory-reports` and press **Deploy**.
3. **Edit code**: replace everything with [worker.js](worker.js) and press **Deploy**.
4. The Worker's **Settings** > **Variables and Secrets** > **Add**: type **Secret**, name `DISCORD_WEBHOOK`,
   value: the channel's webhook URL (Discord: channel settings > Integrations > Webhooks > Copy Webhook URL).
   Deploy.
5. Open `https://victory-reports.<your-subdomain>.workers.dev/` in a browser: it says "VIctory report relay: up".
6. Put that address with `/report` on the end into `launcher/lib/Switches.ps1` (`reports.relay`).

## What it accepts

A POST to `/report` with a text field `content` (the report summary, at most 1,900 characters, starting with
`**Launcher `) and one file field `report` (a `.zip`, at most 8 MB). Anything else is turned away. Mentions are
off, and one address can send at most 6 reports an hour.

If the webhook ever leaks or is deleted: make a new one in Discord and replace the secret (step 4). The launcher
does not change.
