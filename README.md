<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/banner-dark.png"><img src="docs/images/banner-light.png" alt="Hearth" width="480"></picture></p>

<p align="center"><b>Home controls, beautifully calm, on iPhone and iPad.</b><br>A native SwiftUI app for a self-hosted Hearth server: the tiles you arrange, the whole household's Activity, Ask Hearth on device, and a wall tablet that rests like a clock.</p>

<p align="center">
  <img src="docs/images/iphone-home.webp" alt="Hearth's Home dashboard on iPhone" width="260">
  <img src="docs/images/iphone-thermostat.webp" alt="A thermostat open full screen on iPhone" width="260">
  <img src="docs/images/iphone-ask.webp" alt="Ask Hearth on iPhone" width="260">
</p>

<p align="center"><img src="docs/images/preview-thermostat.webp" alt="An iPhone turning the living room thermostat up to 25 degrees on its tile, then down to 23" width="260"><br>Turning the thermostat</p>

## Contents

- [What Hearth is](#what-hearth-is)
- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
  - [1. Run the Hearth server](#1-run-the-hearth-server)
  - [2. Connect your home](#2-connect-your-home)
  - [3. Build and install the app](#3-build-and-install-the-app)
  - [4. Sign in and get started](#4-sign-in-and-get-started)
  - [5. Set up a wall tablet](#5-set-up-a-wall-tablet)
  - [6. Optional: timers](#6-optional-timers)
- [Privacy](#privacy)
- [Troubleshooting and FAQ](#troubleshooting-and-faq)
- [Development](#development)

## What Hearth is

Hearth has two halves:

- **The Hearth server**, a self-hosted Next.js app ([zaintechsavvy/hearth](https://github.com/zaintechsavvy/hearth), MIT). It sits on top of the Home Assistant you already run (and, optionally, a Matter Server, Frigate and Jellyfin), keeps the household's accounts, layouts, Activity and automations in Postgres, and serves the web dashboard. It runs in Docker, as a Home Assistant add-on, or on Vercel.
- **This app**, a native client for iPhone and iPad. It signs in with the same account, shows the same saved layout, rooms, scenes and Activity, and sends every command through the server, so the household PIN, guest rules and Activity attribution all still apply. On top of the web it adds what only a native app can: Apple Intelligence on device, Apple Home devices and cameras, Control Center controls, Live Activities, Siri and Shortcuts, and notifications.

The app has no third-party packages. You can try all of it without a server: the welcome screen offers **Try the demo**, a sample home that runs entirely on the device.

## Features

<table>
  <tr>
    <td width="73%"><img src="docs/images/ipad-wall-home.webp" alt="Hearth's Home dashboard on an iPad in wall tablet mode"></td>
    <td width="27%"><img src="docs/images/iphone-settings.webp" alt="Settings on iPhone"></td>
  </tr>
  <tr>
    <td align="center">Home on a wall iPad</td>
    <td align="center">Settings on iPhone</td>
  </tr>
</table>

### Home dashboard and tiles

- **A grid you build yourself.** Hold anywhere on Home to edit: drag tiles into any cell, resize them, change their icon, colour and label, and add new ones from **Add tile**. Start from a template (filled with your own devices) or an empty page, and split the home into pages and rooms.
- **Sizes per device.** Tiles run from 1×1 to 4×3 on the iPad's grid. A phone keeps the order and picks a phone template for each tile (lists and wide tiles take the full width), and a tile can have its own phone template without changing its size on the iPad or the web.
- **Every kind of tile**: lights that dim and glow in their own colour, switches, fans, thermostats (tap to open full screen and turn the dial), locks, garage doors, gates and blinds, sensors, doorbells, cameras, scenes, music, weather, clock, calendar, reminders, departures, energy, charts, people, vacuums, alarms, leak sensors, and household tiles (timers, bins, plants, packages, medications, notes, appliances, Wi-Fi, countdowns).
- **Show When.** A tile can appear only while a device is in a state (the garage while it is open, a leak sensor while it is wet), only on one kind of screen, or both.
- **Device health.** A health tile lists devices that are offline, longest gone first, then batteries that are running low, emptiest first.
- **Holding to open.** Unlock, Open and Disarm act on a press and hold of the button (about 0.6 seconds; a tap shows how), or open the PIN pad when the household uses a PIN. Scenes and automations can lock and close but never unlock or open.

### Activity

Everything that happened at home, newest first, with who did it: a person, an automation, or a change made in Home Assistant's own app or at the switch on the wall. Noisy devices fold into one line, and tapping a line offers to mute that device; **Muted** lists what you muted.

### Automations and Scenes

When, only if, then: a time, sunrise or sunset, or a device changing; only after dark, between times, or while another device is in a state; then control devices, run a scene, or send an alert. Pause a rule with its switch or snooze it. Scenes are edited in the same place and can be run from the dashboard, Siri and Control Center. Ideas you have not tried yet wait behind one quiet row.

### Ask Hearth

Ask in words or by voice ("dim the kitchen to 30%", "is the garage open?", "run the fan for 10 minutes").

- **On device.** Plain commands and questions about the home are answered at once on the device. Anything open-ended goes to Apple's on-device model (Foundation Models) whenever Apple Intelligence is available. Its tools act through the same path as a tap, so the PIN and guest rules still apply, and an unlock or open waits for a hold below the reply.
- **Voice.** The microphone turns speech into text on the device, with `SpeechAnalyzer` where the device has a model for your language and `SFSpeechRecognizer` held to on-device recognition otherwise.
- **Optional server assistant.** If the server's owner connects an AI provider (Claude, ChatGPT, Grok, Gemini, Groq, Meta, or any OpenAI-compatible server such as Ollama) with an API key, open-ended questions go there first, since it runs a larger model, except ones that name an Apple Home device the server cannot see. On a device without Apple Intelligence the server assistant is the only option.

### Cameras

- **Home Assistant cameras** and **RTSP cameras** (through the server's go2rtc relay) play live over HLS that Hearth relays, with the bearer token on every request. When no frame plays, the tile shows a fresh still every two seconds and tries live again every two minutes.
- **Frigate.** Connect a Frigate NVR on the server for its cameras and what they detected.
- **Apple Home cameras.** Settings, Home, Apple Home lists every camera in the Apple Homes this device's Apple Account can see, streamed by your home hub straight to the device.
- **Doorbell takeover.** A ring fills the screen with that doorbell's camera, including an Apple Home doorbell while the app is open. Picture in Picture and saving snapshots to Photos are offered for server cameras.

### Music

- **Spotify**, **Music Assistant** (through Home Assistant) and each **Jellyfin** server, one at a time behind a switcher in the library: search, playlists, albums, and for Spotify what played lately.
- **Speakers and groups.** The speaker picker lists every speaker the player can reach: its own outputs, speakers it groups with, and the rest, which take the music over or, for Spotify, have Spotify Connect moved to them (an idle Google speaker is woken first). A group's volume moves all its speakers at once, keeping their balance, with each speaker below. Star the speakers you listen on, and music tiles show only what plays on them.

<p align="center"><img src="docs/images/iphone-player.webp" alt="The music player on iPhone, playing on the living room speaker" width="260"></p>

### Wall tablet mode

Turn an iPad (or iPhone) into a wall display from Settings, Wall Tablet:

- **Rests like a clock** after a few quiet minutes: large digits, analog, a luxury dial, words or daylight, or your photos with the clock over them, in a colour and brightness you pick, with an optional dim red at night. The clock drifts a few pixels each minute so nothing burns in.
- **Moments.** When someone switches a light or a fan, or opens a door, window, the lock or the garage from elsewhere, the tablet plays it full screen.
- **Wakes** on a touch, a ring, a door, lock or garage change, the motion sensors you tick, or, with **Wake on approach**, the front camera noticing someone in front of it.
- **Keep the screen awake** Always, While in use, or Never, with a live **Auto-Lock** row showing what is keeping the screen on.

### Apple Home devices, direct

Settings, Home, Apple Home also brings in the lights, plugs, switches, fans, locks, doors, coverings, thermostats and sensors from your Apple Homes, controlled straight through HomeKit on the device. The server never sees them, so Activity, automations and the web do not include them. HomeKit belongs to each device's Apple Account, so each iPhone or iPad turns this on for itself; a tile linked to an Apple Home device shows a quiet stand-in on devices that cannot see it.

### Control Center, Live Activities, Siri and Shortcuts

- **Control Center controls**: **Accessory** (a light, switch or fan), **Door or garage** (locks and closes with one tap; unlocks and opens with two, the first arming the button for four seconds) and **Scene**. They work while the app is closed, through the app group.
- **Live Activities** on the Lock Screen and in the Dynamic Island for an open garage (with a Close button), a fan or device timer, and the doorbell.
- **Siri and Shortcuts**, with no setup: open or close the garage, lock or unlock, run a scene, toggle a device, set brightness, set the thermostat, and turn a room's lights off ("Run Good night in Hearth"). Siri asks out loud before anything that opens the home. A **Focus filter** shows a chosen dashboard page while a Focus is on, such as the Bedroom page in Sleep.

### Notifications

While the app is open or in its short background time, it turns the home stream into notifications, each one you can switch off in Settings, Notifications: a doorbell ring (time sensitive, with the camera's snapshot and View camera), a leak or smoke, a jammed lock, and a door, gate or garage left open after the minutes you choose (with Close). Push delivery while the app is closed, and Live Activities that follow the garage then, need APNs configured on the server; see [Notifications and push](#notifications-and-push).

### Backup and restore

Settings, Appearance, Back Up & Restore exports your pages, their tiles and your background as one file, and imports one to replace everything or add as new pages. Connections, passwords and people never go in the file. The server's own data is backed up on the server; see [Backup and restore](https://github.com/zaintechsavvy/hearth/blob/main/docs/install.md#backup-and-restore).

### Onboarding and the demo home

Signed out, the app opens on a welcome with **Connect to your Hearth** or **Try the demo**. Connecting asks for the Hearth's address, checks it, then signs in. After sign-in, a short first run asks for a name if there is none, shows what brings the home in, asks an iPad whether it lives on a wall, and offers a template; an empty Home then shows a card that opens Connections. The demo home has lights, thermostats, locks, a garage, cameras, a doorbell, music and household tiles, runs with no network, and is how every screenshot here was taken.

## Requirements

**The app**

- iPhone or iPad on **iOS or iPadOS 26** or later.
- A Mac with **Xcode 26** or later (the project is built with Xcode 27.2).
- An **Apple Developer account** to install on a device. The app uses App Groups, HomeKit, Push Notifications and Time Sensitive Notifications; a paid Apple Developer Program membership signs all of them (a free Personal Team cannot sign Push Notifications). The simulator needs no account.
- For Ask Hearth on device: a device with **Apple Intelligence** turned on. Without it, Ask Hearth uses the server's assistant if one is connected.

**The server**

- A 64-bit machine that stays on (`linux/amd64` or `linux/arm64`: a mini PC, a NAS, a Raspberry Pi 4 or 5, Apple silicon), about 512 MB of memory for Hearth and 100 MB for Postgres (2 GB total is comfortable), and about 1 GB of disk. Or Home Assistant OS with the add-on store, or a Vercel account.
- **Home Assistant** (and/or a Matter Server) that the server can reach.
- An address the phone can reach. **HTTPS** is best; a plain `http://` address works only on the local network.

## Installation

### 1. Run the Hearth server

Pick one. The server's [install guide](https://github.com/zaintechsavvy/hearth/blob/main/docs/install.md) covers every option, upgrades, backups and HTTPS in more depth, and every running server has the same guide at `/install`.

#### Docker Compose (recommended)

Every feature works, including alerts, automations, sensor history and timers. On the machine that will run Hearth:

```bash
mkdir hearth && cd hearth
curl -fsSLO https://raw.githubusercontent.com/zaintechsavvy/hearth/main/compose.yml
curl -fsSL -o .env https://raw.githubusercontent.com/zaintechsavvy/hearth/main/.env.example
mkdir go2rtc && curl -fsSL -o go2rtc/go2rtc.yaml https://raw.githubusercontent.com/zaintechsavvy/hearth/main/go2rtc/go2rtc.yaml
sed -i.bak "s|^BETTER_AUTH_SECRET=.*|BETTER_AUTH_SECRET=$(openssl rand -base64 32)|; s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(openssl rand -hex 16)|" .env
docker compose pull && docker compose up -d
```

Or write `compose.yml` yourself:

```yaml
services:
  hearth:
    image: ghcr.io/zaintechsavvy/hearth:latest   # or pin a release, such as :0.1.0
    restart: unless-stopped
    ports:
      - "3000:3000"
    env_file:
      - path: .env
        required: false
    environment:
      DATABASE_URL: ${DATABASE_URL:-postgres://hearth:${POSTGRES_PASSWORD:-hearth}@db:5432/hearth}
      STREAM_RELAY_URL: http://host.docker.internal:1984
    depends_on:
      db:
        condition: service_healthy
    extra_hosts:
      - "host.docker.internal:host-gateway"
    volumes:
      - hearth-data:/data

  db:
    image: postgres:18-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: hearth
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:-hearth}
      POSTGRES_DB: hearth
    volumes:
      - db-data:/var/lib/postgresql
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U hearth -d hearth"]
      interval: 5s
      timeout: 3s
      retries: 10

  # Optional: turns RTSP cameras into streams. Not needed for Home Assistant or Frigate cameras.
  go2rtc:
    image: alexxit/go2rtc:latest
    restart: unless-stopped
    network_mode: host
    volumes:
      - ./go2rtc:/config

volumes:
  hearth-data:
  db-data:
```

and a `.env` beside it:

```bash
BETTER_AUTH_SECRET=<output of: openssl rand -base64 32>
POSTGRES_PASSWORD=<output of: openssl rand -hex 16>
BETTER_AUTH_URL=http://192.168.1.10:3000
TRUSTED_ORIGINS=https://hearth.example.com
DISABLE_SIGNUP=false
```

| Port | What |
| --- | --- |
| `3000` | Hearth: the web app, its API, and the address the app signs in to |
| `1984` | go2rtc's API, used by Hearth for RTSP cameras (host network) |

The image is published for `amd64` and `arm64` at `ghcr.io/zaintechsavvy/hearth` (public; tags `latest`, a release such as `0.1.0`, `main`, `sha-<commit>`). Upgrade with `docker compose pull && docker compose up -d`; Hearth migrates its database as it starts.

**Environment variables**

| Variable | Required | What it does |
| --- | --- | --- |
| `BETTER_AUTH_SECRET` | Yes | At least 32 characters. Signs sessions and encrypts stored tokens, camera passwords and keys. Generate once with `openssl rand -base64 32`, back it up, and never change it. |
| `BETTER_AUTH_URL` | Vercel | The address people open Hearth at, such as `http://192.168.1.10:3000` or `https://hearth.example.com`. |
| `TRUSTED_ORIGINS` | | Other addresses Hearth is opened at, comma separated. |
| `DATABASE_URL` | Vercel | Postgres to use. With Compose it points at the bundled `db`; outside Compose and without it, Hearth uses an embedded Postgres (PGlite) in `DATABASE_PATH`. |
| `POSTGRES_PASSWORD` | Compose | The bundled Postgres password. Only takes effect the first time the database starts. |
| `DATABASE_PATH` | | Where PGlite keeps its files (`/data/pglite` in the image). |
| `STREAM_RELAY_URL` | | The go2rtc relay for RTSP cameras. Compose sets it. |
| `TRANSITLAND_URL` | | A self-hosted Transitland server for the departures tile. |
| `SPOTIFY_CLIENT_ID` | | Your Spotify developer app's Client ID (or paste it in Settings, Spotify). |
| `QSTASH_TOKEN`, `QSTASH_CURRENT_SIGNING_KEY`, `QSTASH_NEXT_SIGNING_KEY`, `QSTASH_URL` | | Vercel only: Upstash QStash for device timers. See [step 6](#6-optional-timers). |
| `CRON_SECRET` | | Vercel only: lets the scheduled sweep look at every home. |
| `DISABLE_SIGNUP` | | `true` closes sign up once your household has its accounts. |
| `PUSH_CONTACT` | | Optional contact push services see, such as `mailto:admin@example.com`. |
| `HEARTH_MONITOR` | | `off` stops the background monitor (automations, alerts, history). |

To try Hearth with a single container and no Compose:

```bash
docker run -d --name hearth --restart unless-stopped -p 3000:3000 \
  -v hearth-data:/data \
  -e BETTER_AUTH_SECRET="$(openssl rand -base64 32)" \
  -e BETTER_AUTH_URL=http://localhost:3000 \
  ghcr.io/zaintechsavvy/hearth:latest
```

Save that secret, and stop it with `docker stop`, never `docker kill`, so the embedded database closes cleanly.

#### Home Assistant add-on

1. In Home Assistant, open **Settings**, **Apps** (called **Add-ons** before 2026.2), the store, then the menu in the top corner, **Repositories**.
2. Add `https://github.com/zaintechsavvy/hearth`.
3. Install **Hearth**, start it, and choose **Open web UI** (or open `http://homeassistant.local:3000`).

The add-on makes its own secret, keeps its database inside the add-on, and is included in Home Assistant backups. It runs on port 3000 rather than in the sidebar. Its options are `url`, `trusted_origins`, `secret`, `database_url`, `stream_relay_url` and `disable_signup`; see its [documentation](https://github.com/zaintechsavvy/hearth/blob/main/homeassistant-addon/hearth/DOCS.md).

#### Vercel

[![Deploy with Vercel](https://vercel.com/button)](https://vercel.com/new/clone?repository-url=https%3A%2F%2Fgithub.com%2Fzaintechsavvy%2Fhearth&project-name=hearth&repository-name=hearth&env=BETTER_AUTH_SECRET,BETTER_AUTH_URL&envDescription=BETTER_AUTH_SECRET%20is%20a%20long%20random%20value%20%28openssl%20rand%20-base64%2032%29%20that%20you%20keep%20forever.%20BETTER_AUTH_URL%20is%20the%20address%20you%20will%20open%20Hearth%20at%2C%20such%20as%20https%3A%2F%2F%3Cproject%3E.vercel.app%3B%20you%20can%20correct%20it%20after%20the%20first%20deploy.&envLink=https%3A%2F%2Fgithub.com%2Fzaintechsavvy%2Fhearth%2Fblob%2Fmain%2Fdocs%2Fvercel.md&stores=%5B%7B%22type%22%3A%22integration%22%2C%22integrationSlug%22%3A%22neon%22%2C%22productSlug%22%3A%22neon%22%2C%22protocol%22%3A%22storage%22%7D%5D)

The button copies Hearth into your GitHub account, creates a Neon Postgres database (`DATABASE_URL`), and asks for `BETTER_AUTH_SECRET` and `BETTER_AUTH_URL` (correct it under **Settings**, **Environment Variables** if Vercel's address differs, then redeploy). Vercel gives you HTTPS, but Home Assistant then needs a public address (Home Assistant Cloud or a Tailscale Funnel), and alerts, automations and sensor history, which need a server that stays on, are limited. See [docs/vercel.md](https://github.com/zaintechsavvy/hearth/blob/main/docs/vercel.md).

#### Then

1. Open the server in a browser and **create your account**. Everyone in the household gets their own account (or an invite as a member or guest); once everyone has one, set `DISABLE_SIGNUP=true`.
2. If you open Hearth by IP or another name, put that in `BETTER_AUTH_URL` or `TRUSTED_ORIGINS` and restart.
3. For use away from home, give the server HTTPS: Caddy, nginx, Traefik or `tailscale serve --bg 3000` (see [Reverse proxy and HTTPS](https://github.com/zaintechsavvy/hearth/blob/main/docs/install.md#reverse-proxy-and-https)).

### 2. Connect your home

Connections are made once, by the household's owner, and every screen picks them up. Add them from Settings, Connections in the web app or in the app itself. Hearth adds nothing to the dashboard on its own: choose **Add tile**, pick a type, and Hearth lists the matching devices by room.

**Home Assistant.** In Home Assistant, open your profile, **Security**, and under **Long-lived access tokens** choose **Create token**; name it Hearth and copy it (it is shown once). In Hearth, add a **Home Assistant** connection with the address and the token. From Docker, use Home Assistant's IP (`http://192.168.1.10:8123`) rather than `homeassistant.local`, which containers cannot resolve.

**Matter.** To talk straight to a Matter Server: on Home Assistant OS, open the **Matter Server** app (add-on), **Configuration**, **Network**, **Show disabled ports**, enter `5580`, save and restart it, then add a **Matter server** connection at `ws://<home-assistant-ip>:5580/ws`. Standalone, run `ghcr.io/matter-js/matterjs-server:stable` with host networking. Connect Home Assistant or its Matter Server, not both, or each Matter device appears twice.

**Frigate.** Add a **Frigate** connection at its address, such as `http://frigate.local:5000`. Port 5000 needs no sign-in; on the authenticated port (usually 8971) add a username and password or a token.

**Cameras over RTSP.** With go2rtc running (Compose starts it), add a camera in Settings, Cameras with its RTSP address (`rtsp://192.168.1.20:554/stream1`), username and password. Home Assistant cameras need nothing extra.

**Jellyfin.** In Jellyfin, open the **Dashboard**, **API Keys**, and add one for Hearth. Add a **Jellyfin** connection with the address (`http://jellyfin.local:8096`), the key and your username. Its music appears in the music library.

**Music Assistant.** Install Music Assistant in Home Assistant; its players and library come through the Home Assistant connection with nothing else to set up.

**Spotify.** Create an app in the [Spotify developer dashboard](https://developer.spotify.com/dashboard), add `hearth-spotify://callback` as its Redirect URI, then set `SPOTIFY_CLIENT_ID` or paste the Client ID in Settings, Spotify, and sign in there. Spotify sends the sign-in straight back to the app, which hands the code to the server, so a Hearth on plain `http` at home connects too.

**AI assistant (optional).** The owner can connect an AI provider with an API key in the web app's Settings; Ask Hearth then uses it as described [above](#ask-hearth).

**Apple Home.** This one is per device, in the app: see [step 4](#4-sign-in-and-get-started).

### 3. Build and install the app

1. Clone this repository and open `Hearth.xcodeproj` in Xcode 26 or later.
2. **Signing.** Select the project, then for each target (**Hearth**, **HearthWidgets**, **HearthNotificationService**, and the two UI test targets if you run them) open **Signing & Capabilities** and choose your **Team**.
3. **Bundle identifiers and the App Group.** Bundle IDs are unique across Apple accounts, so on your own team replace the `com.zaintechsavvy.hearth` prefix with your own (for example `com.example.hearth`) on every target, keeping the suffixes: `.widgets`, `.notification-service`, `.uitests`, `.flows-uitests`. The app and both extensions share the App Group `group.com.zaintechsavvy.hearth` for the server address, the Keychain session and the controls' snapshot; change it to your own (`group.com.example.hearth`) in all three `.entitlements` files under `Config/` and in `AppGroup.id` (`Hearth/Core/Networking/AppGroup.swift`), and register it on your App IDs. Keep the HomeKit, Push Notifications and Time Sensitive Notifications capabilities.
4. **Run on a device.** Connect the iPhone or iPad (turn on **Developer Mode** in Settings, Privacy & Security the first time), choose it as the destination, and run the **Hearth** scheme. The first install may ask you to trust the developer in Settings, General, VPN & Device Management.
5. **Simulator.** Choose any iOS 26 or later simulator and run; simulator builds need no team. From the command line:

   ```bash
   xcodebuild -project Hearth.xcodeproj -scheme Hearth \
     -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
   ```

> **Wall tablets and the debugger.** While Xcode's debugger is attached, iOS does not auto-lock the device, so a tablet launched from Xcode never turns its screen off however wall tablet mode is set. After installing, stop the run in Xcode and open Hearth from the Home Screen to see the real Auto-Lock behaviour.

Development builds use a provisioning profile that expires (after 7 days with a free account, a year with a paid one); run from Xcode again to renew it.

### 4. Sign in and get started

1. Open Hearth and choose **Connect to your Hearth**.
2. Enter your server's full address, such as `https://hearth.example.com` or `http://192.168.1.10:3000`. The app checks that a Hearth answers there, and for a local address says that iOS will ask for local network access; allow it.
3. Sign in with the account you made on the server, or create one.
4. The first run, shown once per account on each Hearth:
   1. **What should we call you?**, if the account has no name yet.
   2. **Bring your home in**: what the server already connects, or Connect Home Assistant, and Add Apple Home from this device, which explains itself before iOS asks for Home access.
   3. On iPad, **Will this iPad live on a wall?** Wall display turns on wall tablet mode.
   4. **Start from a template**, filled with your own devices, once there are devices and the dashboard is empty.
5. Hold anywhere on Home to edit. Settings, Notifications explains what notifications bring and asks for permission; Settings, Setup Guide opens the server's guide.

Settings, Account has **Sign Out**. The session token stays in the Keychain; cookies are never stored.

### 5. Set up a wall tablet

1. On the tablet, open Settings, **Wall Tablet** in Hearth and turn on **Use this screen as a wall tablet**. Pick the clock face, colour, brightness, night hours and what wakes it.
2. Set **Keep the screen awake** to **Always** for a screen that should stay lit, or **While in use** to let iOS turn it off after the minutes you choose.
3. In iOS Settings, **Display & Brightness**, **Auto-Lock**: set **Never** for an always-on wall display, or a short time with **While in use**.
4. Lock the tablet to Hearth with **Guided Access**: iOS Settings, **Accessibility**, **Guided Access**, turn it on and set a passcode, then open Hearth and triple-click the top (or Home) button to start it. Guided Access has its own **Display Auto-Lock** under that same setting, which replaces the system Auto-Lock while it runs.
5. Plug the tablet in. Check the **Auto-Lock** row at the bottom of the Wall Tablet settings: it shows live what, if anything, is keeping the screen on (Keep the screen awake, Wake on approach's camera, a video, an Apple Home camera, the microphone).

Remember the [debugger caveat](#3-build-and-install-the-app): open Hearth from the Home Screen, not from Xcode, to test Auto-Lock.

### 6. Optional: timers

Device timers ("run the fan for 10 minutes") have to end while nobody is looking:

- **Docker or the add-on**: nothing to do; the server keeps timers in memory.
- **Vercel**: create a free [Upstash](https://console.upstash.com) account, open **QStash**, and copy `QSTASH_TOKEN`, `QSTASH_CURRENT_SIGNING_KEY` and `QSTASH_NEXT_SIGNING_KEY` into the project's environment variables (and `QSTASH_URL` if the console shows one other than `https://qstash.upstash.io`). QStash calls `<BETTER_AUTH_URL>/api/timers/fire`, so `BETTER_AUTH_URL` must be the production address. Without them, timers are refused.
- **Apple Home devices**: their timers are set on your **Apple Home hub** (an Apple TV or HomePod set up in the Home app) so they fire with the app closed. Without a hub, timers for Apple Home devices are refused.

## Privacy

Hearth is built so your home's data stays with you.

**On the device, never sent anywhere**

- **Ask Hearth on device** runs on Apple Intelligence's on-device model. Its questions and answers stay on the device.
- **Voice** is transcribed on the device (`SpeechAnalyzer`, or `SFSpeechRecognizer` with `requiresOnDeviceRecognition`); the audio is never recorded or sent.
- **Apple Home** devices and cameras are read and controlled through HomeKit on the device. Their states, video and controls never leave the device; the server only stores a tile's link (the accessory's identifier, name, room and home) so other devices can match it.
- **Wake on approach** looks at the front camera's frames on the device twice a second. Nothing is recorded or sent, and the camera indicator stays on while it watches.
- The session token is kept in the Keychain. No cookies are stored.

**On your own server**

- Everything else goes to the Hearth server you run: your account, layouts, Activity, automations, and every command, which the server forwards to Home Assistant, Matter, Frigate or Jellyfin. Passwords are hashed with scrypt, and Home Assistant tokens, camera passwords and API keys are encrypted at rest with a key derived from `BETTER_AUTH_SECRET`.
- Self-hosted on Docker or the add-on, all of it stays on your network. On Vercel, it lives in your own Vercel project and database.
- **Ask Hearth with the server assistant** sends the question to your server, which sends it, with the devices it needs, to the AI provider the owner configured. With none configured, nothing goes to any AI provider.

**Third parties, only the ones you connect**

- **Spotify**, once you sign in to it (through the server); music artwork loads from the music service.
- **The AI provider** you configure on the server, if any.
- **Upstash QStash**, if you use it for timers on Vercel (only the timer and the device it ends).
- **Apple**, for the platform services you use: push notifications through APNs once the server sends them, and HomeKit through your own Apple Account.

**No analytics, no tracking.** Neither the app nor the server contains any analytics, telemetry, crash reporting or advertising SDK (the app has no third-party packages at all), and there is no account with us. The app talks only to the server address you give it, the services above, and links you open yourself (such as a parcel carrier's tracking page).

## Troubleshooting and FAQ

**An Apple Home camera or device shows a stand-in on one iPhone or iPad.** HomeKit gives each device its own identifiers for the same accessory, so a tile linked on one device is matched on another by the name, room and home it carries (or the tile's label), and the match is remembered. The other device needs Settings, Home, Apple Home turned on, Home access allowed, and an Apple Account that can see that home (invite it in the Home app). If the accessory was renamed before the match was made, relink the tile there. On the web, Apple Home tiles always show a stand-in.

**Apple Home asks for nothing, or says access is denied.** The switch is per device and makes the Home permission request the first time it is turned on. If you declined, allow Hearth in iOS Settings, Privacy & Security, **HomeKit**. "Restricted" means Screen Time or a device profile blocks HomeKit. On your own signing team, the App ID needs the HomeKit capability.

**Timers are refused.** On Vercel, add the three `QSTASH_` variables ([step 6](#6-optional-timers)) and make sure `BETTER_AUTH_URL` is the production address. For an Apple Home device, set up a home hub in the Home app ("Timers need an Apple home hub").

**The wall tablet never turns its screen off.** It was launched from Xcode, and the attached debugger stops auto-lock; open it from the Home Screen. Otherwise check the **Auto-Lock** row in Wall Tablet settings for what is holding the screen on (for example **Wake on approach**, which keeps the iPad awake while its camera runs), and, under Guided Access, its own Display Auto-Lock.

**An artist's top songs on Spotify look like search results.** Spotify does not give an app in development mode an artist's top tracks, so Hearth shows the leading songs a search for the artist finds instead. Development mode also caps how many results Spotify returns per type and limits sign-in to the users you add in the Spotify dashboard; Spotify's extended quota lifts these.

**Sign-in fails.** Use the server's full address including `http://` or `https://` and the port. That address must be `BETTER_AUTH_URL` or in `TRUSTED_ORIGINS`. A plain `http://` address works only on the local network, and the app needs local network access (iOS Settings, Privacy & Security, Local Network, Hearth).

**It works at home but not away.** A LAN address cannot be reached from outside; give the server an HTTPS address (Tailscale, or a reverse proxy) and sign in with that.

**Cameras do not play.** RTSP cameras need go2rtc running and reachable (on Docker Desktop for Mac or Windows, turn on host networking). Home Assistant and Frigate cameras stream through them and need no relay. While a stream cannot start, the tile shows stills and retries.

**No notifications while the app is closed.** Without APNs on the server, notifications come only while the app is open or in its short background time. Banners also need full permission from Settings, Notifications in Hearth.

**Ask Hearth says "No assistant yet".** The device has no Apple Intelligence (or it is off, or its model is still downloading) and the server has no AI provider. Turn on Apple Intelligence in iOS Settings, or have the owner connect one.

**Each Matter device appears twice.** You connected both Home Assistant and its Matter Server. Hide one copy while editing, or keep only one connection.

**Stored connections stopped working after reinstalling the server.** `BETTER_AUTH_SECRET` changed; put the old one back, or add the connections again.

## Development

### Build and run

Open `Hearth.xcodeproj` and run the **Hearth** scheme, or:

```bash
xcodebuild -project Hearth.xcodeproj -scheme Hearth \
  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
```

No third-party packages. The project uses Xcode's synchronized folders, so a file added under `Hearth/` is in the target without touching `project.pbxproj`.

### Targets

| Target | What it is |
| --- | --- |
| `Hearth` | The app |
| `HearthWidgets` | The widget extension: the Hearth widget, Control Center controls and the Live Activity UI |
| `HearthNotificationService` | Adds a camera snapshot to a notification |
| `HearthFlowsUITests` | UI tests for the welcome, choosing a Hearth, signing in without a name, Appearance, the demo doorbell's notification on the Home Screen, signing in, leaving the demo from Account, the first run's home, Apple Home primer, name, wall and template steps, tabs, Ask Hearth from Home, a new automation, a room, waking the sleeping Google speaker from the speaker picker, Activity's grouped lines and muting from an entry, and wall tablet mode upright and on its side (nothing under the corner menu, no tiles overlapping, its settings unfolding in place, waking and closing a moment) |
| `HearthUITests` | UI tests for the dashboard: holding to edit, moving, customizing, adding, identifying a light while adding, leaving editing, dimming a light, the thermostat opening full screen, shrinking back and turning, and holding Unlock on the front door (a full hold unlocks, an early release does nothing, a tap shows the hint, and with the PIN a tap opens the PIN pad) |

### Tests

```bash
xcodebuild test -project Hearth.xcodeproj -scheme Hearth \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

runs both UI test targets against the demo home and attaches a screenshot at each step.

### Project structure

| Folder | What lives there |
| --- | --- |
| `Hearth/App` | The app entry, the root view, and the tabs: Home, Activity, Automations and Settings, a bottom bar on iPhone and a top bar that opens into a sidebar on iPad |
| `Hearth/Core/Models` | Codable types matching the server JSON: `Device`, `DeviceCommand`, `HomeSnapshot`, layout tiles, Activity |
| `Hearth/Core/Networking` | `APIClient` (every server call), the `/api/home/stream` reader, the Keychain and the App Group |
| `Hearth/Core/State` | `AppModel` (account and background), `HomeStore` (the live home and optimistic commands), `DemoHome` |
| `Hearth/Core/UI` | Shared styling, the tile surface and gestures, the wallpaper |
| `Hearth/Core/Intents`, `Core/Widgets`, `Core/LiveActivities` | App Intents (devices, scenes, rooms), widget tiles and views with the two-tap `ArmedAction`, and Live Activity attributes and views, shared with the extensions |
| `Hearth/Features/<Feature>` | One folder per screen or area: Dashboard, Editing, Activity, Automations, Scenes, Assistant, Cameras, AppleHome, Music, Wall, Settings, Onboarding, Everyday, Household, Gadgets, Intents, Notifications |
| `HearthWidgets` | The widget extension: the Hearth widget, Control Center controls, and the Live Activity UI |
| `HearthNotificationService` | The notification service extension |
| `Config` | Entitlements and the extensions' Info.plists |

### Signing in, against a server

Signing in asks for an email and a password, against `https://hearth-kappa-six.vercel.app` (the public demo server) unless **Use another Hearth** gives another address. The server must have better-auth's `bearer` plugin enabled, as `src/lib/auth.ts` does. Sign-in returns a signed token, which the app keeps in the Keychain and sends as `Authorization: Bearer`. Cookies are never stored. A plain `http://` address works only on the local network.

**Try the demo home** runs a sample home on the device, with no server and no network. A device picker's Start Identifying moves the next device someone switches or presses to the top; the demo home has nothing to press, so there it switches one of the listed lights or switches two seconds later.

### Extensions

`Hearth/Core` is compiled into the app and into both extensions (a second synchronized group, `Core (shared)`, points at it), so anything added there must be extension-safe: no `UIApplication.shared`, and nothing that only the app target defines. The extensions build with `APPLICATION_EXTENSION_API_ONLY`, which turns a slip into a compile error. The demo home's cameras and music live under `Features`, so `DemoCameras.swift`, `DemoMusic.swift` and `SpotifyAPI.swift` are added to the extensions one by one in the `Hearth` folder's exceptions; a model `Core` needs belongs in `Core/Models` rather than beside a view in `Features`.

They reach the home through `HomeService`: the app's live `HomeStore` while the app runs, otherwise the server address in the app group `group.com.zaintechsavvy.hearth` and the session token, which the Keychain keeps under the same group. The app writes its latest snapshot to the group as `home.json` and reloads widgets and controls whenever the home changes.

The demo home lives in the app's memory. A widget or control that runs while the app is closed changes `home.json` at once and queues the command in the group, and the app replays the queue as it comes to the front, so both agree. Siri and Shortcuts actions (`Features/Intents`) are compiled into the app alone: the system runs an App Shortcut in a bundle that declares its intent and needs the `AppShortcutsProvider` there, so the widget extension declares only what its buttons and controls run (`DeviceActionIntent`, `ConfirmedActionIntent`, `SetPowerIntent`, `SceneButtonIntent` and `ThermostatStepIntent`), and the notification service extension leaves out `Core/Intents`, `Core/Widgets` and `Core/LiveActivities` (its exceptions in the `Core (shared)` group).

### Confirming what opens the home

In the app, Unlock, Open and Disarm act on a press and hold of the button itself (about 0.6 seconds; a tap shows how, and VoiceOver asks first), or with the PIN method open the PIN pad straight away. Siri asks out loud when the household holds to confirm; with the PIN method, or from a widget or control, the intent continues in the app and opens that device's controls, to be held or given the PIN.

Widgets and controls only get taps, so opening a garage, door or gate and unlocking take two: the first tap arms the button, which reads "Tap to open" for four seconds (`ArmedAction`, kept in the app group so every widget and control showing the device agrees), and a second tap inside that window sends it. A widget's timeline has an entry at the moment it lapses, so its button reverts on its own; a control reverts the next time Control Center asks for its value, and a tap after it lapsed arms it again rather than acting. `ConfirmedActionIntent` requires an unlocked device. With the PIN method the second tap continues in the app's PIN pad. Locking and closing take one tap. The server enforces the PIN and the guest rules either way.

### Widget

There is one widget, **Hearth**, on the Home Screen (small, medium, large), in StandBy and on the Lock Screen (circular, rectangular, inline). Edit Widget has one setting, an ordered list of accessories: any light, switch, fan, blind, lock, garage door or gate, thermostat or scene, up to four on a small widget, six on a medium, eight on a large, one on the Lock Screen and two in its rectangle. Left empty, it shows the top of the first dashboard page (two, four or eight tiles). It keeps the Favourites widget's kind and identifiers, so a placed Favourites widget becomes Hearth with its picks.

The grid follows what is chosen and the size, like a small dashboard. One fills the widget; two stack on a small or large widget and sit side by side on a medium; three or four make a two by two grid, and a medium's five or six three columns; a short last row stretches across. The widget turns off the system's content margins and insets its tiles by Apple's tighter 11 point margin for grouped shapes (less where the system's own margins are smaller, as in StandBy), with 6 points between tiles, whose corners follow the widget's (`ContainerRelativeShape`). Each tile is the whole button and lays itself out for its cell, roomy, a short strip or a small square:

| Accessory | Tile |
| --- | --- |
| Light, switch, fan, blind | Lit when on, with its level; a tap toggles it, or opens or closes a blind |
| Lock, garage door, gate | Its state, such as Open 12 min, beside or above a large action area; two taps to unlock or open, one to lock or close |
| Thermostat | The dashboard's tile without the dial: the target in large digits, tinted warm or cool by its mode, with minus and plus |
| Scene | A tap runs it |

### Controls

**Accessory**, a toggle for a light, switch or fan (it keeps the old Light or switch control's kind and configuration); **Door or garage**, for a lock, garage door or gate, which locks or closes with one tap and unlocks or opens with two through `ConfirmedActionIntent` (it keeps the old Garage door control's kind; a lock or garage left on an Accessory control reads as unchosen); and **Scene**. Each picker offers only its own kinds. Cameras are not offered.

### In the simulator

Simulator builds embed the entitlements, so the app group works without a team or provisioning profile, and the extensions see the demo home through it. If the group is missing in a simulator build, the extensions fall back to their own demo home.

What works in the simulator, checked with XCUITest driving SpringBoard (`XCUIApplication(bundleIdentifier: "com.apple.springboard")`):

- **Widgets**: the Home Screen gallery shows Hearth in its three sizes, and the Lock Screen gallery in its circle, rectangle and line. Touch and hold it, Edit Widget, picks its accessories, in order. Tapping a tile toggles the device; with the app closed the system launches it in the background to run the intent, and the app shows the change when opened. Open and Unlock arm on the first tap and act on the second; the simulator redraws a widget a second or two after the tap, so the ring shows about two of its four seconds. Customize on the Home Screen switches to Dark, Clear and Tinted, and `xcrun simctl ui <udid> appearance dark` switches the app's own light and dark.
- **Controls**: Control Center, touch and hold, Add a Control lists Accessory, Door or garage and Scene. Accessory switches a light with no prompt; Door or garage locks and closes with one tap and unlocks and opens with two, the first showing a tapping hand (in a large control, "Tap to unlock").
- **Live Activities**: Lock Screen and Dynamic Island on an iPhone with an island. The garage's Close button closes the demo garage.
- **Notifications**: local notifications show the snapshot and actions. View camera opens that camera full screen; Open garage opens the garage's controls. `xcrun simctl push <udid> com.zaintechsavvy.hearth payload.apns` delivers a payload with the same actions, but the simulator does not run the notification service extension for it, so no snapshot is attached.
- **App Intents**: Shortcuts, Library, Hearth lists the App Shortcuts with the demo home's devices and rooms; tapping one runs it in the app.

What cannot be tried in the simulator: the Focus filter (the simulator's Settings has no Focus; the action shows in Shortcuts as Set Hearth Focus Filter), Face ID or a passcode before an Open or Unlock (the simulator has no passcode, so `.requiresAuthentication` never prompts), Siri by voice, APNs delivery and Live Activity push updates, and the camera snapshot from the notification service extension. The simulator has no HomeKit cameras (the HomeKit Accessory Simulator does not stream video), so the demo home has a sample Apple Home camera, Garden, on its Cameras page once the switch is on; the permission prompt and its states are real.

### Launch arguments

| Argument | Does |
| --- | --- |
| `-demo YES` / `-demo NO` | Start in the demo home, or signed out of it |
| `-tab activity\|automations\|settings` | Start on a tab |
| `-page <page id>` | Pick a dashboard page (the demo home also has `climate`, `everyday`, `household`, `gadgets` and `cameras`) |
| `-tile <tile id>` | Open a tile's sheet, or a thermostat full screen (such as `tile-thermostat`) |
| `-automation <id\|new\|scene>` | Open the automation or scene editor |
| `-player <tile id>`, `-playerPanel library\|queue\|speakers`, `-playerCover NO` | Open a music tile's full player, one of its panels, or start it without the cover |
| `-libraryOpen <id>`, `-librarySearch <text>` | With the library open, open a demo album or playlist (`demo:album:2`, `demo:playlist:1`) or start a search |
| `-settings <section>` | Open a Settings section: `connections`, `appleHome`, `rooms`, `cameras`, `calendars`, `household`, `automations`, `security`, `bedtime`, `alerts`, `appearance`, `headerLights`, `wall`, `backup`, `spotify` or `account` |
| `-ask YES` | Open Ask Hearth |
| `-edit YES` | Start editing |
| `-welcome YES\|name\|home\|appleHome\|wall\|template\|server\|signin` | Run the first run over any home or open one of its steps, or, signed out, open on choosing a Hearth or on signing in |
| `-ring YES` | Ring the demo doorbell just after launch |
| `-wallRest YES`, `-wallNight YES\|NO`, `-wallTime HH:mm`, `-wallMoment light\|fan\|lock\|garage\|door\|window\|leak\|doorbell` | Wall tablet: start resting, pin the night window, set the clock, play a moment |
| `-holdHint <seconds>` | Keep the "Hold to unlock" hint up longer than its 1.5 seconds, for UI tests |
| `-signInServer`, `-signInEmail`, `-signInPassword` | Debug builds: sign in on launch |
| `-gallery widgets`, `-gallery activity`, `-activity garage,fan,doorbell,timer` | Debug builds: draw the Hearth widget with one, two and four accessories or the Live Activities in the app for screenshots, or start sample Live Activities |

The screenshots in this README were taken on the demo home in dark mode with Frosted tiles at 15%, `-demo YES -theme dark -tileStyle frosted -tileOpacity '<real>0.15</real>'`, plus, for example, `-tile tile-thermostat`, `-ask YES` or `-tab settings`, and drawn in an iPhone or iPad frame; the animated preview was recorded with `xcrun simctl io <udid> recordVideo` while a UI test drove the demo home.

### Notifications and push

While the app runs, in front or in the background, `HomeAlerts` turns what the home stream reports into local notifications, each only if it is on in Settings, Notifications, in the server's words: a doorbell ring (time sensitive, with the doorbell camera's snapshot, View camera and Dismiss), a leak or smoke (a critical alert with the critical sound when allowed, otherwise time sensitive), a jammed lock (time sensitive), and a door, gate or the garage still open after the chosen minutes (a cover offers Close). In front, the doorbell takeover answers a ring, so that notification only waits in Notification Center. Leaving the screen keeps the stream open for the short background time iOS grants (about 30 seconds, `BackgroundGrace`), then closes it. Once the app is suspended or quit, nothing arrives until the server sends APNs pushes, below. Banners need full permission from Settings, Notifications; the quiet provisional permission at launch puts them in Notification Center only.

**Critical alerts are not live yet.** Settings, Notifications asks for `.criticalAlert` along with the rest, and `HomeAlert` sends a leak or smoke with `UNNotificationSound.defaultCritical` and `interruptionLevel = .critical` whenever `criticalAlertSetting` is `.enabled`. That only happens once the app is signed with the `com.apple.developer.usernotifications.critical-alerts` entitlement, which Apple grants on request: https://developer.apple.com/contact/request/notifications-critical-alerts-entitlement. Do not add it to `Config/Hearth.entitlements` before Apple approves it, since signing fails for a profile without it. Once granted, add it there with `true`, and the app asks for critical alerts the next time someone taps Allow in Settings, Notifications.

The app registers its APNs token with `POST /api/v1/push/apns` (`{ token, environment, bundleId, label }`; `DELETE` with `{ token }` on sign out), stored per person in `apns_device` beside the Web Push subscriptions. A server with an Apple key (`APNS_KEY`, `APNS_KEY_ID`, `APNS_TEAM_ID`; see the server's `docs/push.md`) sends its alerts there and answers `{ push, leftOpen }`, kept in `Push.server`: with `push`, `HomeAlerts` leaves the doorbell, leaks and smoke and jammed locks to the server, and with `leftOpen` (a server with a monitor) doors left open too, so nothing arrives twice. A server without a key answers `{ push: false }` and the app posts them all itself.

Payloads the app understands: `aps.category` is `garage` (Open garage, View camera), `doorbell` (View camera, Dismiss), `camera` (View camera) or `left-open` (Close); `deviceId` names the device; `cameraId` with `"mutable-content": 1` makes the service extension attach `/api/cameras/<id>/snapshot`; `"interruption-level": "time-sensitive"` breaks through Focus, and once the entitlement above is granted, a leak or smoke can send `"interruption-level": "critical"` with `"sound": { "critical": 1, "name": "default", "volume": 1 }`. Open garage opens the garage's controls. A door's "still open" notification is removed once the stream reports it shut.

**Live Activities never claim a state nobody confirmed.** They start locally from the stream, but only from a home the stream just reported (`HomeStore.isCurrent`), never the one cached at launch. A garage activity is requested with `pushType: .token`, and each token from `pushTokenUpdates` goes to `POST /api/v1/push/live-activity` (`{ activityId, token, kind, deviceId, environment, shown }`). When the server answers `push: true`, it updates the activity through APNs as the door moves and ends it once closed, and the activity is trusted for an hour (`stale-date`). Otherwise the app keeps it: its stale date is three minutes out, extended while the stream is live, after which the widget shows "Last seen open · 2:14 PM" dimmed; and when the app leaves the screen the activity ends with its last state and leaves the Lock Screen four minutes later, coming back if the door is still open when the app returns. Push-to-start is not used.

### Cameras

Cameras play live over HLS that Hearth relays, so AVPlayer sends the bearer token with every playlist and segment: Home Assistant cameras through `/api/devices/<id>/camera/hls`, and RTSP cameras through go2rtc's HLS at `/api/v1/cameras/<id>/hls/stream.m3u8`. When no frame plays, the tile shows a fresh still every two seconds and tries live again every two minutes, as the web does. iOS has no WebRTC without a package, so the doorbell's Talk is web only.

**Apple Home.** Settings, Home, Apple Home has one switch per device, kept in `UserDefaults`, because HomeKit belongs to the device's Apple Account rather than the household. Turning it on makes the `HMHomeManager`, which asks for Home access; `Features/Cameras/HomeKit` lists every home's camera profiles with their room and reachability, streams with `HMCameraStreamControl` and takes stills with `HMCameraSnapshotControl`, both shown in `HMCameraView`. `Features/AppleHome` does the same for the other accessories, as devices with ids `homekit:<accessory>:<service>`. Both live under `Features` because HomeKit is not available to the extensions that share `Core`. Tiles link a camera as `homekit:<accessory UUID>` with its name, room and home, so other devices can match it; on the web, and on a device that cannot see that home, the tile is a quiet stand-in rather than an error. An Apple Home doorbell rings the doorbell takeover while the app is open. HomeKit draws its video itself, so Picture in Picture is not offered for these cameras, and a saved snapshot is a drawing of the view. Signing needs the HomeKit capability on the App ID (`com.apple.developer.homekit` in `Config/Hearth.entitlements`).
