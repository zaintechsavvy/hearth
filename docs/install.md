# Installing Hearth

Hearth runs in three places. Pick the one that matches what you already have.

| Where | Good for | Needs |
| --- | --- | --- |
| [Docker](#docker) | A mini PC, NAS, or Raspberry Pi that stays on. Every feature works. | Docker with Compose |
| [Home Assistant add-on](#home-assistant-add-on) | Home Assistant OS or Supervised, with nothing else to run. Every feature works. | Home Assistant with the app (add-on) store |
| [Vercel](#vercel) | Trying Hearth, or a hosted dashboard with no machine at home. | A Vercel account and a Home Assistant reachable from the internet |

Alerts, automations, sensor history and timers need a server that stays on, so on Vercel some of them are limited; see [What works differently on Vercel](vercel.md#what-works-differently-on-vercel).

## Requirements

- **A 64-bit machine.** Images are published for `linux/amd64` (Intel and AMD) and `linux/arm64` (Raspberry Pi 4 and 5 on a 64-bit OS, Apple silicon, most ARM NAS boxes). 32-bit ARM (`armv7`) is not supported.
- **Memory.** Plan for about 512 MB for Hearth and 100 MB for Postgres. A machine with 2 GB or more is comfortable.
- **Disk.** About 1 GB for images, plus your data, which stays small.
- **Network.** Hearth must reach Home Assistant (and the Matter Server, if you use it). The browsers and tablets that open Hearth must reach Hearth.

## Docker

### Quick start

```bash
mkdir hearth && cd hearth
curl -fsSLO https://raw.githubusercontent.com/zaintechsavvy/hearth/main/compose.yml
curl -fsSL -o .env https://raw.githubusercontent.com/zaintechsavvy/hearth/main/.env.example
mkdir go2rtc && curl -fsSL -o go2rtc/go2rtc.yaml https://raw.githubusercontent.com/zaintechsavvy/hearth/main/go2rtc/go2rtc.yaml
sed -i.bak "s|^BETTER_AUTH_SECRET=.*|BETTER_AUTH_SECRET=$(openssl rand -base64 32)|; s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(openssl rand -hex 16)|" .env
docker compose pull
docker compose up -d
```

Open `http://<that machine>:3000` and create an account. Compose starts three containers: Hearth, a Postgres server for its data (`db`), and the go2rtc camera relay. Hearth creates and updates its tables every time it starts.

If you open Hearth by IP or by another name (for example `http://192.168.1.10:3000`), put that address in `BETTER_AUTH_URL`, or add it to `TRUSTED_ORIGINS`, then run `docker compose up -d` again. Once everyone in your household has an account, set `DISABLE_SIGNUP=true`.

Prefer to build the image yourself? Clone the repository, uncomment `build: .` in `compose.yml`, and run `docker compose up -d --build`.

### One container, no Compose

To try Hearth with nothing else, run the image on its own. It keeps its data in an embedded Postgres (PGlite) in the `/data` volume:

```bash
docker run -d --name hearth --restart unless-stopped -p 3000:3000 \
  -v hearth-data:/data \
  -e BETTER_AUTH_SECRET="$(openssl rand -base64 32)" \
  -e BETTER_AUTH_URL=http://localhost:3000 \
  ghcr.io/zaintechsavvy/hearth:latest
```

Save the secret you used: a new one on the next `docker run` signs everyone out and makes stored tokens unreadable. Stop it with `docker stop`, never `docker kill`, so PGlite can close its files. For a Hearth you rely on, use Compose and its Postgres server, which recovers cleanly from power cuts.

## Home Assistant add-on

1. In Home Assistant, open **Settings**, **Apps** (called **Add-ons** before 2026.2), the store, then the menu in the top corner, **Repositories**.
2. Add `https://github.com/zaintechsavvy/hearth`.
3. Install **Hearth**, start it, and choose **Open web UI**.

The add-on keeps everything inside Home Assistant: its database is an embedded Postgres in the add-on's data folder, it makes its own secret on first start, and Home Assistant backups include both. It does not open in the sidebar through ingress, because Hearth must be served from the root of its address; it runs on port 3000 instead. The [add-on documentation](../homeassistant-addon/hearth/DOCS.md) covers its options, using a separate Postgres add-on, and why ingress is off.

## Vercel

[![Deploy with Vercel](https://vercel.com/button)](https://vercel.com/new/clone?repository-url=https%3A%2F%2Fgithub.com%2Fzaintechsavvy%2Fhearth&project-name=hearth&repository-name=hearth&env=BETTER_AUTH_SECRET,BETTER_AUTH_URL&envDescription=BETTER_AUTH_SECRET%20is%20a%20long%20random%20value%20%28openssl%20rand%20-base64%2032%29%20that%20you%20keep%20forever.%20BETTER_AUTH_URL%20is%20the%20address%20you%20will%20open%20Hearth%20at%2C%20such%20as%20https%3A%2F%2F%3Cproject%3E.vercel.app%3B%20you%20can%20correct%20it%20after%20the%20first%20deploy.&envLink=https%3A%2F%2Fgithub.com%2Fzaintechsavvy%2Fhearth%2Fblob%2Fmain%2Fdocs%2Fvercel.md&stores=%5B%7B%22type%22%3A%22integration%22%2C%22integrationSlug%22%3A%22neon%22%2C%22productSlug%22%3A%22neon%22%2C%22protocol%22%3A%22storage%22%7D%5D)

The button copies Hearth into your GitHub account, asks for `BETTER_AUTH_SECRET` and `BETTER_AUTH_URL`, and creates a Neon Postgres database, which adds `DATABASE_URL`. Each production deploy creates or updates the tables before it builds. If the address Vercel gives you differs from the `BETTER_AUTH_URL` you entered, correct it under **Settings**, **Environment Variables**, and redeploy. [docs/vercel.md](vercel.md) covers the optional settings, the five-minute background sweep, and what works differently there.

## Environment variables

Docker reads these from `.env`, next to `compose.yml`; Vercel from the project's environment variables; the add-on from its options. The examples pass Hearth's checks but are placeholders: generate your own secrets.

| Variable | Example | What it does |
| --- | --- | --- |
| `BETTER_AUTH_SECRET` | `replace-with-output-of-openssl-rand-base64-32` | Required, at least 32 characters. Signs sessions and encrypts stored tokens, camera passwords and keys. Generate it with `openssl rand -base64 32` and never change it. |
| `BETTER_AUTH_URL` | `http://192.168.1.10:3000` | The address people open Hearth at. Sign in only accepts requests from it and `TRUSTED_ORIGINS`. Required on Vercel. |
| `TRUSTED_ORIGINS` | `http://hearth.local:3000,https://hearth.example.com` | Other addresses Hearth is opened at, comma separated. |
| `DATABASE_URL` | `postgresql://user:password@ep-example-pooler.us-east-2.aws.neon.tech/hearth?sslmode=require` | Postgres to use. With Compose it points at the `db` service unless you set it; without it and outside Compose, Hearth uses the embedded PGlite. Required on Vercel. |
| `DATABASE_URL_UNPOOLED` | `postgresql://user:password@ep-example.us-east-2.aws.neon.tech/hearth?sslmode=require` | Vercel only, added by Neon. The direct connection migrations use before a deploy. |
| `POSTGRES_PASSWORD` | `replace-with-openssl-rand-hex-16` | Compose only. The password of the bundled Postgres. It only takes effect the first time the database starts; use letters and digits so it fits in a URL. |
| `DATABASE_PATH` | `data/pglite` | Where the embedded PGlite keeps its files. The image sets `/data/pglite`. |
| `STREAM_RELAY_URL` | `http://localhost:1984` | The go2rtc relay for RTSP cameras. Compose sets it to the bundled relay. Each person can override it in **Settings**, **Connections**. |
| `TRANSITLAND_URL` | `https://transit.example.com` | A self-hosted Transitland server for the departures tile. Leave unset for transit.land. |
| `SPOTIFY_CLIENT_ID` | `0123456789abcdef0123456789abcdef` | Optional. Your Spotify app's Client ID; it can be pasted in Settings instead. Register `hearth-spotify://callback` as a Redirect URI for the app, and `<BETTER_AUTH_URL>/api/spotify/callback` for the web when that is https. Spotify accepts no plain http address but `127.0.0.1`. |
| `QSTASH_TOKEN`, `QSTASH_CURRENT_SIGNING_KEY`, `QSTASH_NEXT_SIGNING_KEY` | From the Upstash console | Vercel only. Upstash QStash ends device timers there. A server that stays on needs none. |
| `QSTASH_URL` | `https://qstash.upstash.io` | Only if the Upstash console shows a different QStash address. |
| `CRON_SECRET` | `replace-with-output-of-openssl-rand-hex-32` | Vercel only. Lets the scheduled sweep look at every home; see [docs/vercel.md](vercel.md). |
| `DISABLE_SIGNUP` | `true` | Closes sign up once your household has its accounts. |
| `PUSH_CONTACT` | `mailto:admin@example.com` | Optional. The contact push services see on alerts. |
| `HEARTH_MONITOR` | `off` | Optional. Stops the background monitor (automations, alerts, history) on a server that stays on. |

## Connecting your home

### Home Assistant

1. In Home Assistant, open your profile, then **Security**, and under **Long-lived access tokens** choose **Create token**. Name it Hearth and copy it; Home Assistant shows it once.
2. In Hearth, open **Settings**, **Connections**, **Add**, **Home Assistant**. Paste the address and the token.

Use an address Hearth's server can reach. From Docker, `http://homeassistant.local:8123` often fails because containers do not see mDNS names; use the IP, such as `http://192.168.1.10:8123`. From Vercel, use a public address such as Home Assistant Cloud or a Tailscale Funnel.

### Matter

Hearth can also talk straight to a Matter Server over its WebSocket.

- **Home Assistant OS**: open the **Matter Server** app (add-on), then **Configuration**, **Network**, **Show disabled ports**, enter `5580`, save and restart it. Connect Hearth to `ws://<home-assistant-ip>:5580/ws`.
- **Standalone**: run `ghcr.io/matter-js/matterjs-server:stable` with host networking, and connect to `ws://<that machine>:5580/ws`.

Connect Home Assistant or its Matter Server, not both, or each Matter device appears twice. The README explains [how the two paths differ](../README.md#how-hearth-works-with-home-assistant-and-matter).

### Phones, tablets and the iOS app

Open Hearth in the browser and add it to the home screen. Phones only install it as an app, and only receive alerts, from an HTTPS address they trust; see [Reverse proxy and HTTPS](#reverse-proxy-and-https).

The native app for iPhone and iPad lives in this repository's `apple/` folder, and [its README](../apple/README.md) covers building and installing it. It signs in to your own Hearth server with the same account. Give it the server's full address, and use one the phone can reach wherever it is, ideally HTTPS.

## Upgrading and pinning versions

Images are tagged:

| Tag | Points at |
| --- | --- |
| `latest` | The newest release. |
| `0.2.14`, `0.2` | A release, or the newest patch of a minor version. |
| `main` | The newest commit on `main`, before it is released. |
| `sha-<commit>` | One exact build. |

To upgrade with Compose:

```bash
docker compose pull
docker compose up -d
```

Hearth applies any database changes as it starts. To upgrade only when you choose, replace `latest` in `compose.yml` with a version, such as `ghcr.io/zaintechsavvy/hearth:0.2.14`. **Settings** shows the commit a screen is running, so you can check a tablet has picked up the new version. Back up before upgrading: an older version cannot always read a database a newer one has changed.

The add-on updates through Home Assistant. A Vercel copy updates when you pull the latest changes from upstream into your copy of the repository.

## Backup and restore

Back up two things: the database, and `BETTER_AUTH_SECRET`. **Without the secret, a restored database is no use for its stored secrets**: Home Assistant tokens, camera passwords, calendar links and API keys are encrypted with it and cannot be read, and everyone has to sign in again. Keep a copy of `.env` somewhere safe.

With Compose:

```bash
docker compose exec -T db pg_dump -U hearth -d hearth -Fc > hearth.dump
```

To restore, stop Hearth, load the dump, and start it again:

```bash
docker compose stop hearth
docker compose exec -T db pg_restore -U hearth -d hearth --clean --if-exists < hearth.dump
docker compose start hearth
```

With the single container and PGlite, stop it and copy the volume:

```bash
docker stop hearth
docker run --rm -v hearth-data:/data -v "$PWD":/backup alpine tar czf /backup/hearth-data.tgz -C /data .
docker start hearth
```

On Vercel with Neon, use Neon's branches and point-in-time restore, or run `pg_dump "$DATABASE_URL_UNPOOLED" -Fc > hearth.dump`. The add-on is included in Home Assistant backups.

## Reverse proxy and HTTPS

Whichever you use, set `BETTER_AUTH_URL` to the `https://` address and restart Hearth. Live updates are a long-lived Server-Sent Events stream (`/api/home/stream`), so the proxy must not buffer responses or close idle connections quickly. Only expose Hearth to the internet once `DISABLE_SIGNUP=true`.

**Caddy** fetches a certificate for your domain on its own:

```caddyfile
hearth.example.com {
	reverse_proxy localhost:3000
}
```

**nginx**:

```nginx
server {
    listen 443 ssl;
    server_name hearth.example.com;
    ssl_certificate     /etc/letsencrypt/live/hearth.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/hearth.example.com/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering off;
        proxy_read_timeout 1h;
    }
}
```

**Traefik**, added to the `hearth` service in `compose.yml` when Traefik runs in the same Compose project with a `websecure` entry point and a certificate resolver called `letsencrypt`:

```yaml
    labels:
      - traefik.enable=true
      - traefik.http.routers.hearth.rule=Host(`hearth.example.com`)
      - traefik.http.routers.hearth.entrypoints=websecure
      - traefik.http.routers.hearth.tls.certresolver=letsencrypt
      - traefik.http.services.hearth.loadbalancer.server.port=3000
```

**Tailscale** gives Hearth a real certificate with no domain and no open ports, reachable only from your own devices. Install Tailscale on the Hearth machine and your phones, turn on HTTPS for your tailnet in the Tailscale admin console, then:

```bash
tailscale serve --bg 3000
```

Hearth is then at `https://<machine>.<tailnet>.ts.net`; set that as `BETTER_AUTH_URL` or add it to `TRUSTED_ORIGINS`. [docs/https.md](https.md) also covers trusting a local certificate on phones during development.

## Troubleshooting

- **Every page says "Finish setting up Hearth".** `BETTER_AUTH_SECRET` is missing or shorter than 32 characters, or, on Vercel, `DATABASE_URL` or `BETTER_AUTH_URL` is missing. The page lists which.
- **Sign in or sign up fails from one device but not another.** The address in that browser is not `BETTER_AUTH_URL` or in `TRUSTED_ORIGINS`. Add it, exactly as typed including the port, and restart.
- **`docker compose pull` says the image is denied or not found.** Check the tag exists, and that the machine is 64-bit: `no matching manifest for linux/arm/v7` means a 32-bit OS.
- **Hearth cannot connect to Postgres after you changed `POSTGRES_PASSWORD`.** Postgres keeps the password from its first start. Change it back, or change it inside Postgres with `ALTER USER hearth PASSWORD '...'`.
- **Upgrading the `db` image to a new Postgres major version.** Postgres cannot open an older major version's files. Back up with `pg_dump`, remove the `db-data` volume, start the new version, and restore.
- **Home Assistant will not connect from Docker.** Use its IP instead of `homeassistant.local`, and check the token still exists in your Home Assistant profile.
- **The dashboard does not update until you reload.** A proxy is buffering the live stream; turn buffering off as in the nginx recipe.
- **Cameras do not play.** go2rtc runs with host networking, which works on Linux. On Docker Desktop for Mac or Windows, turn on host networking in its settings or run go2rtc elsewhere and point `STREAM_RELAY_URL` at it. Cameras from Home Assistant stream through Home Assistant and need no relay.
- **A phone will not install Hearth or turn on alerts.** It needs HTTPS from an address it trusts; see [Reverse proxy and HTTPS](#reverse-proxy-and-https).
- **The embedded database will not open after a crash.** PGlite needs a clean shutdown. Stop the container with `docker stop`, give it time, and for a Hearth you rely on, move to Compose's Postgres server.
- **Stored connections stopped working after a reinstall.** `BETTER_AUTH_SECRET` changed. Put the old one back; otherwise remove and add the connections again.
