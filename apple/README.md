# Hearth for iPhone and iPad

A native SwiftUI client for a Hearth server. It signs in with the same account, shows the same saved layout, rooms, scenes and Activity, and sends every command through the server, so the household PIN, guest rules and Activity attribution all still apply.

## Requirements

- Xcode 26 or later (built with Xcode 27.2), iOS and iPadOS 26 or later.
- No third-party packages.

## Build and run

Open `apple/Hearth.xcodeproj` and run the **Hearth** scheme. From the command line:

```bash
cd apple
xcodebuild -project Hearth.xcodeproj -scheme Hearth \
  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
```

The project uses Xcode's synchronized folders, so a file added under `Hearth/` is in the target without touching `project.pbxproj`.

## Signing in

The app asks for the Hearth address (`https://hearth-kappa-six.vercel.app` by default), an email and a password. The server must have better-auth's `bearer` plugin enabled, as `src/lib/auth.ts` does. Sign-in returns a signed token, which the app keeps in the Keychain and sends as `Authorization: Bearer`. Cookies are never stored. A plain `http://` address works only on the local network.

**Open the demo home** runs a sample home on the device, with no server and no network. Launch with `-demo YES` to start in it.

## Layout

| Folder | What lives there |
| --- | --- |
| `Hearth/App` | The app entry, the root view, and the tabs (a bottom bar on iPhone; a sidebar with rooms on iPad) |
| `Hearth/Core/Models` | Codable types matching the server JSON: `Device`, `DeviceCommand`, `HomeSnapshot`, layout tiles, Activity |
| `Hearth/Core/Networking` | `APIClient` (every server call), the `/api/home/stream` reader, and the Keychain |
| `Hearth/Core/State` | `AppModel` (account and background), `HomeStore` (the live home and optimistic commands), `DemoHome` |
| `Hearth/Core/UI` | Shared styling, the tile surface and gestures, the wallpaper |
| `Hearth/Features/<Feature>` | One folder per screen: Dashboard (grid, tiles, sheets), Activity, Automations, Settings, SignIn |

## Launch arguments for screenshots

`-tab activity|automations|settings` starts on a tab, and `-tile <tile id>` opens a tile's sheet. `-page <page id>` picks a dashboard page (the demo home also has `everyday`, `household` and `gadgets`), `-automation <id|new|scene>` opens the automation or scene editor, `-player <tile id>` opens a music tile's full player, `-playerPanel library|queue|speakers` opens one of its panels, and `-playerCover NO` starts it without the cover. In the demo home, `-ring YES` rings the doorbell just after launch. Debug builds also take `-signInServer`, `-signInEmail` and `-signInPassword`, which sign in on launch. For wall tablet mode, `-wallRest YES` starts resting, `-wallNight YES|NO` pins the night window, `-wallTime HH:mm` sets the clock, `-wallMoment light|fan|lock|garage|door|window|leak|doorbell` plays a moment, and `-settings wall` opens its settings. `-settings <section>` opens any Settings section, `-search <text>` starts a search, `-ask YES` opens Ask Hearth, `-edit YES` starts editing, and `-welcome YES` shows the first run.

## Cameras

Cameras play live over HLS that Hearth relays, so AVPlayer sends the bearer token with every playlist and segment: Home Assistant cameras through `/api/devices/<id>/camera/hls`, and RTSP cameras through go2rtc's HLS at `/api/v1/cameras/<id>/hls/stream.m3u8`. When no frame plays, the tile shows a fresh still every two seconds and tries live again every two minutes, as the web does. iOS has no WebRTC without a package, so the doorbell's Talk is web only.
