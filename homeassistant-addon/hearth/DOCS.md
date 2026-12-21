# Hearth

Hearth is a calm dashboard for a tablet on the wall. This add-on runs it on the same machine as Home Assistant.

## Install

1. In Home Assistant, open **Settings**, **Apps** (called **Add-ons** before 2026.2), then the store, then the menu in the top corner, **Repositories**.
2. Add `https://github.com/zaintechsavvy/hearth` and close the dialog.
3. Find **Hearth** in the store, choose **Install**, then **Start**. The first start builds a small layer on top of the published image, which takes a minute.
4. Choose **Open web UI**, or open `http://homeassistant.local:3000` or your Home Assistant's IP address with port 3000. Create your account.

Hearth connects to this Home Assistant by itself, so your devices are there when you finish setting up. It shows in **Settings**, **Connections** as **This Home Assistant**, with no token to paste. There are no options to fill in.

The add-on runs on 64-bit machines only: `amd64` (Intel and AMD mini PCs, most virtual machines) and `aarch64` (Raspberry Pi 4 and 5 with the 64-bit Home Assistant OS, Home Assistant Green and Yellow). Plan for about 512 MB of free memory for Hearth.

## Options

| Option | What it does |
| --- | --- |
| `url` | Leave empty. Hearth accepts any address on your home network or tailnet: `homeassistant.local`, a `192.168.` or `10.` IP address, a Tailscale `100.` address or `.ts.net` name. Set it to the `https://` address of a reverse proxy, as under HTTPS below. |
| `trusted_origins` | Addresses outside your home network that you open Hearth at, comma separated, such as a public `https://` name. |
| `secret` | Leave empty. The add-on makes a random secret on first start and keeps it in its data folder. Set it only to move an existing Hearth here; it must be at least 32 characters. |
| `database_url` | Leave empty to keep Hearth's data inside the add-on. Set a Postgres connection string to use a database elsewhere. |
| `stream_relay_url` | A go2rtc relay for RTSP cameras added directly in Hearth. Not needed for cameras that come from Home Assistant. |
| `disable_signup` | Turn on once everyone in your household has an account. |

Restart the add-on after changing an option.

## Where your data lives

Hearth keeps its database inside the add-on, in an embedded Postgres (PGlite) under the add-on's data folder. There is nothing else to install, and Home Assistant backups include it along with the secret. The add-on is stopped briefly while a backup runs, so the copy is always consistent.

If you would rather run a separate Postgres server, install a Postgres add-on from the community store, create a `hearth` database and user in it, and set `database_url`, for example `postgres://hearth:password@<postgres add-on hostname>:5432/hearth`. The hostname is shown on that add-on's **Info** page. Hearth creates its tables on the next start. Switching starts with an empty database; nothing is copied from the embedded one.

## Why there is no sidebar panel

Home Assistant's ingress serves an add-on from a changing sub-path (`/api/hassio_ingress/<token>/`). Hearth is a Next.js app that expects to be served from the root of its address: its pages, scripts and API calls all use absolute paths, and a Next.js base path is fixed when the image is built. Running under ingress would need changes to Hearth itself, so ingress is off and Hearth is served on its own port, 3000. For the same reason Hearth keeps its own accounts instead of signing in through Home Assistant.

You can still add it to the sidebar: open **Settings**, **Dashboards**, **Add dashboard**, **Webpage**, and enter Hearth's address. Browsers only show it there when both use the same scheme, so an `https://` Home Assistant needs an `https://` Hearth.

## HTTPS

Phones need HTTPS to install Hearth as an app and to receive alerts. Put an HTTPS reverse proxy in front of port 3000, such as the NGINX Proxy Manager add-on with your own domain, set that `https://` address as `url`, and restart. The install guide, [docs/install.md](https://github.com/zaintechsavvy/hearth/blob/main/docs/install.md), has recipes for Caddy, nginx, Traefik and Tailscale.

## Away from home

Install the Tailscale add-on in Home Assistant and Hearth finds an address that works anywhere on your tailnet by itself. It shows in **Settings**, **Account**, under **Away from home**, where the owner can change it to another address. The iPhone and iPad app uses it whenever the home address does not answer, and the app's invite links carry it.

## Upgrading

Updates appear in Home Assistant like any other add-on. Each add-on version runs the Hearth image with the same version number, and Hearth applies any database changes when it starts.

## Troubleshooting

- **The sign in page says the request is not allowed**: the address in your browser is not on your home network. Add it to `trusted_origins` and restart.
- **"Finish setting up Hearth"**: a `secret` you set is shorter than 32 characters. Clear it to let the add-on make one.
- **This Home Assistant is not responding**: restart the add-on. If you removed it, it comes back on the next visit to the dashboard while no other Home Assistant is connected.
