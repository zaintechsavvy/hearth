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

## UI tests

`xcodebuild test -project Hearth.xcodeproj -scheme Hearth -destination 'platform=iOS Simulator,name=iPhone 17 Pro'` runs both UI test targets against the demo home: `HearthFlowsUITests` (the tour, the welcome, signing in, leaving the demo from Account, the first run's connect and template steps, tabs, search, a new automation, a room, waking the sleeping Google speaker from the speaker picker, Activity's grouped lines and muting from an entry, and wall tablet mode upright and on its side: nothing under the corner menu, no tiles overlapping, its settings pages, waking and closing a moment) and `HearthUITests` (holding to edit, moving, customizing, adding, leaving editing, dimming a light, the thermostat opening full screen, shrinking back and turning, and holding Unlock on the front door: a full hold unlocks, an early release does nothing, a tap shows the hint, and with the PIN a tap opens the PIN pad), which attaches a screenshot at each step.

## Signing in

Signed out, the app opens on a short tour of four pages (tiles, Activity, the wall tablet and holding to unlock), each with Skip and Continue, then a welcome with two ways in: **Sign in** and **Try the demo home**. Signing in asks for an email and a password, against `https://hearth-kappa-six.vercel.app` unless **Use another Hearth** gives another address; a local address says first that iOS will ask about the local network. Once signed in, a home with no connection gets one step to connect Home Assistant (or open the server's demo home), and an empty dashboard a step to start from a template. A returning person goes straight to Home. Settings ends with an Account row whose page has **Sign Out**, or **Leave Demo Home** in the demo; either returns to the tour. Notifications are asked for in full only from Settings, Notifications, after a line on what they bring. The server must have better-auth's `bearer` plugin enabled, as `src/lib/auth.ts` does. Sign-in returns a signed token, which the app keeps in the Keychain and sends as `Authorization: Bearer`. Cookies are never stored. A plain `http://` address works only on the local network.

**Try the demo home** runs a sample home on the device, with no server and no network. Launch with `-demo YES` to start in it, or `-demo NO` to start signed out of it.

## Layout

| Folder | What lives there |
| --- | --- |
| `Hearth/App` | The app entry, the root view, and the tabs: Home, Activity, Automations, Settings and Search, a bottom bar on iPhone and a top bar that opens into a sidebar on iPad |
| `Hearth/Core/Models` | Codable types matching the server JSON: `Device`, `DeviceCommand`, `HomeSnapshot`, layout tiles, Activity |
| `Hearth/Core/Networking` | `APIClient` (every server call), the `/api/home/stream` reader, and the Keychain |
| `Hearth/Core/State` | `AppModel` (account and background), `HomeStore` (the live home and optimistic commands), `DemoHome` |
| `Hearth/Core/UI` | Shared styling, the tile surface and gestures, the wallpaper |
| `Hearth/Features/<Feature>` | One folder per screen: Dashboard (grid, tiles, sheets), Activity, Automations, Settings, Onboarding |
| `Hearth/Core/Intents`, `Core/Widgets`, `Core/LiveActivities` | App Intents (devices, scenes, rooms), widget tiles and views, and Live Activity attributes and views, shared with the extensions |
| `HearthWidgets` | The widget extension: Home Screen, StandBy and Lock Screen widgets, Control Center controls, and the Live Activity UI |
| `HearthNotificationService` | Adds a camera snapshot to a notification |
| `Config` | Entitlements and the extensions' Info.plists |
| `HearthFlowsUITests` | UI tests for the welcome, signing in, the first run's steps, switching tabs, search, making an automation, opening a room, Activity's grouping and muting, and wall tablet mode's layout |
| `HearthUITests` | UI tests for the dashboard: holding to edit, moving, customizing, adding, leaving editing, dimming a light, the thermostat full screen, and holding Unlock |

## Extensions

`Hearth/Core` is compiled into the app and into both extensions (a second synchronized group, `Core (shared)`, points at it), so anything added there must be extension-safe: no `UIApplication.shared`, and nothing that only the app target defines. The extensions build with `APPLICATION_EXTENSION_API_ONLY`, which turns a slip into a compile error. The demo home's cameras and music live under `Features`, so `DemoCameras.swift`, `DemoMusic.swift` and `SpotifyAPI.swift` are added to the extensions one by one in the `Hearth` folder's exceptions; a model `Core` needs belongs in `Core/Models` rather than beside a view in `Features`.

They reach the home through `HomeService`: the app's live `HomeStore` while the app runs, otherwise the server address in the app group `group.com.zaintechsavvy.hearth` and the session token, which the Keychain keeps under the same group. The app writes its latest snapshot to the group as `home.json` and reloads widgets and controls whenever the home changes.

The demo home lives in the app's memory. A widget or control that runs while the app is closed changes `home.json` at once and queues the command in the group, and the app replays the queue as it comes to the front, so both agree. Siri and Shortcuts actions (`Features/Intents`) are compiled into the app alone: the system runs an App Shortcut in a bundle that declares its intent and needs the `AppShortcutsProvider` there, so the widget extension declares only what its buttons and controls run (`DeviceActionIntent`, `ConfirmedActionIntent`, `SetPowerIntent`, `SceneButtonIntent` and `ThermostatStepIntent`), and the notification service extension leaves out `Core/Intents`, `Core/Widgets` and `Core/LiveActivities` (its exceptions in the `Core (shared)` group).

Anything that opens the home still needs confirming. In the app, Unlock, Open and Disarm act on a press and hold of the button itself (about 0.6 seconds; a tap shows how, and VoiceOver asks first), or with the PIN method open the PIN pad straight away. Siri asks out loud when the household holds to confirm; with the PIN method, or from a widget or control, the intent continues in the app and opens that device's controls, to be held or given the PIN. The server enforces the PIN and the guest rules either way.

Siri asks out loud when the household holds to confirm. Widgets and controls only get taps, so opening a garage, door or gate and unlocking take two: the first tap arms the button, which reads "Tap to open" with a ring counting down four seconds (`ArmedAction`, kept in the app group so every widget showing the device agrees), and a second tap inside that window sends it. A widget's timeline has an entry at the moment it lapses, so the button reverts on its own; a control reverts the next time Control Center asks for its value, and a tap after it lapsed arms it again rather than acting. `ConfirmedActionIntent` requires an unlocked device. With the PIN method the second tap continues in the app's PIN pad. Locking and closing take one tap. The server enforces the PIN and the guest rules either way.

## Widgets

There is one widget, **Hearth**, on the Home Screen (small, medium, large), in StandBy and on the Lock Screen (circular, rectangular, inline). Edit Widget has one setting, an ordered list of accessories: any light, switch, fan, blind, lock, garage door or gate, thermostat or scene, up to four on a small widget, six on a medium, eight on a large, one on the Lock Screen and two in its rectangle. Left empty, it shows the top of the first dashboard page (two, four or eight tiles). It keeps the Favourites widget's kind and identifiers, so a placed Favourites widget becomes Hearth with its picks.

The grid follows what is chosen and the size, like a small dashboard. One fills the widget; two stack on a small or large widget and sit side by side on a medium; three or four make a two by two grid, and a medium's five or six three columns; a short last row stretches across. The widget turns off the system's content margins and insets its tiles by Apple's tighter 11 point margin for grouped shapes (less where the system's own margins are smaller, as in StandBy), with 6 points between tiles, whose corners follow the widget's (`ContainerRelativeShape`). Each tile is the whole button and lays itself out for its cell, roomy, a short strip or a small square:

| Accessory | Tile |
| --- | --- |
| Light, switch, fan, blind | Lit when on, with its level; a tap toggles it, or opens or closes a blind |
| Lock, garage door, gate | Its state, such as Open 12 min, beside or above a large action area; two taps to unlock or open, one to lock or close |
| Thermostat | The dashboard's tile without the dial: the target in large digits, tinted warm or cool by its mode, with minus and plus |
| Scene | A tap runs it |

Controls: **Accessory**, a toggle for a light, switch or fan (it keeps the old Light or switch control's kind and configuration); **Door or garage**, for a lock, garage door or gate, which locks or closes with one tap and unlocks or opens with two through `ConfirmedActionIntent`, which needs an unlocked device (it keeps the old Garage door control's kind; a lock or garage left on an Accessory control reads as unchosen); and **Scene**. Each picker offers only its own kinds. Widgets follow light and dark, and in the tinted and clear Home Screen styles and StandBy's night mode draw without colour fills, so nothing relies on colour alone. Cameras are not offered.

## Trying the extras in the simulator

Settings, **Try the extras** (in the demo home, and in debug builds when signed in) starts each Live Activity, sends a local notification for each category with its camera snapshot and actions, and says where to add each extra. `-settings extras` opens it. Sending a notification asks for full permission, so banners show; the quiet provisional request at launch stays.

Simulator builds embed the entitlements, so the app group works without a team or provisioning profile, and the extensions see the demo home through it. If the group is missing in a simulator build, the extensions fall back to their own demo home.

What works in the simulator, and how it was checked with XCUITest driving SpringBoard (`XCUIApplication(bundleIdentifier: "com.apple.springboard")`):

- **Widgets**: the Home Screen gallery shows Hearth in its three sizes, and the Lock Screen gallery in its circle, rectangle and line. Touch and hold it, Edit Widget, picks its accessories, in order. Tapping a tile toggles the device; with the app closed the system launches it in the background to run the intent, and the app shows the change when opened. Open and Unlock arm on the first tap and act on the second; the simulator redraws a widget a second or two after the tap, so the ring shows about two of its four seconds. Customize on the Home Screen switches to Dark, Clear and Tinted, and `xcrun simctl ui <udid> appearance dark` switches the app's own light and dark.
- **Controls**: Control Center, touch and hold, Add a Control lists Accessory, Door or garage and Scene. Accessory switches a light with no prompt; Door or garage locks and closes with one tap and unlocks and opens with two, the first showing a tapping hand (in a large control, "Tap to unlock").
- **Live Activities**: Lock Screen and Dynamic Island on an iPhone with an island. The garage's Close button closes the demo garage.
- **Notifications**: local notifications show the snapshot and actions. View camera opens that camera full screen; Open garage opens the garage's controls. `xcrun simctl push <udid> com.zaintechsavvy.hearth payload.apns` delivers a payload with the same actions, but the simulator does not run the notification service extension for it, so no snapshot is attached.
- **App Intents**: Shortcuts, Library, Hearth lists the App Shortcuts with the demo home's devices and rooms; tapping one runs it in the app.

What cannot be tried in the simulator: the Focus filter (the simulator's Settings has no Focus; the action shows in Shortcuts as Set Hearth Focus Filter), StandBy and its night mode, Face ID or a passcode before an Open or Unlock (the simulator has no passcode, so `.requiresAuthentication` never prompts), Siri by voice, APNs delivery and Live Activity push updates, and the camera snapshot from the notification service extension.

Debug builds take `-gallery widgets` or `-gallery activity`, which draw the Hearth widget with one, two and four accessories (without their backgrounds, which only the system draws) and Live Activities in the app for screenshots, and `-activity garage,fan,doorbell,timer`, which starts sample Live Activities.

## Notifications and push

The app registers its APNs token with `POST /api/v1/push/apns` (`{ token, environment, bundleId, label }`; `DELETE` with `{ token }` on sign out), stored per person in `apns_device` beside the Web Push subscriptions. Nothing sends to those tokens yet. To send, the server needs:

- An APNs auth key (`.p8`) from the Apple Developer account that signs the app, with its key ID and team ID, for example as `APNS_KEY`, `APNS_KEY_ID` and `APNS_TEAM_ID`, sealed like other secrets.
- A sender in the home monitor that signs a JWT (ES256) and posts to `api.push.apple.com`, or `api.sandbox.push.apple.com` for tokens registered as `sandbox`, with `apns-topic` set to the token's `bundleId`. Self-hosted servers for an App Store build would go through a relay that holds the key instead.

Payloads the app understands: `aps.category` is `garage` (Open garage, View camera), `doorbell` or `camera` (View camera); `deviceId` names the device; `cameraId` with `"mutable-content": 1` makes the service extension attach `/api/cameras/<id>/snapshot`; `"interruption-level": "time-sensitive"` breaks through Focus. Open garage opens the garage's controls.

Live Activities start locally from the stream. Push updates and push-to-start would use the same key with `apns-push-type: liveactivity`, sending to each activity's `pushTokenUpdates` and to `Activity<HearthActivity>.pushToStartTokenUpdates`; `LiveActivityCenter` requests activities with `pushType: nil` until then.

## Launch arguments for screenshots

`-tab activity|automations|settings` starts on a tab, and `-tile <tile id>` opens a tile's sheet, or a thermostat full screen. `-page <page id>` picks a dashboard page (the demo home also has `climate`, `everyday`, `household` and `gadgets`), `-automation <id|new|scene>` opens the automation or scene editor, `-player <tile id>` opens a music tile's full player, `-playerPanel library|queue|speakers` opens one of its panels, and `-playerCover NO` starts it without the cover. With the library open, `-libraryOpen <id>` opens a demo album or playlist (such as `demo:album:2` or `demo:playlist:1`) and `-librarySearch <text>` starts a search. In the demo home, `-ring YES` rings the doorbell just after launch. Debug builds also take `-signInServer`, `-signInEmail` and `-signInPassword`, which sign in on launch. For wall tablet mode, `-wallRest YES` starts resting, `-wallNight YES|NO` pins the night window, `-wallTime HH:mm` sets the clock, `-wallMoment light|fan|lock|garage|door|window|leak|doorbell` plays a moment, and `-settings wall` opens its settings. `-settings <section>` opens any Settings section, `-search <text>` starts a search, `-ask YES` opens Ask Hearth from Search, `-edit YES` starts editing, `-welcome YES` shows the first run's connect step over any home, `-welcome template` its template step, and `-welcome signin`, signed out, opens on signing in. `-holdHint <seconds>` keeps the "Hold to unlock" hint up longer than its 1.5 seconds, for UI tests.

## Cameras

Cameras play live over HLS that Hearth relays, so AVPlayer sends the bearer token with every playlist and segment: Home Assistant cameras through `/api/devices/<id>/camera/hls`, and RTSP cameras through go2rtc's HLS at `/api/v1/cameras/<id>/hls/stream.m3u8`. When no frame plays, the tile shows a fresh still every two seconds and tries live again every two minutes, as the web does. iOS has no WebRTC without a package, so the doorbell's Talk is web only.

### Apple Home

Settings, Cameras, Apple Home has one switch per device, kept in `UserDefaults`, because HomeKit belongs to the device's Apple Account rather than the household. Turning it on makes the `HMHomeManager`, which asks for Home access; `Features/Cameras/HomeKit` lists every home's camera profiles with their room and reachability, streams with `HMCameraStreamControl` and takes stills with `HMCameraSnapshotControl`, both shown in `HMCameraView`. It lives under `Features` because HomeKit is not available to the extensions that share `Core`. Tiles link a camera as `homekit:<accessory UUID>`; on the web, and on a device that cannot see that home, the tile is a quiet stand-in rather than an error. An Apple Home doorbell rings the doorbell takeover while the app is open. HomeKit draws its video itself, so Picture in Picture is not offered for these cameras, and a saved snapshot is a drawing of the view.

The simulator has no HomeKit cameras (the HomeKit Accessory Simulator does not stream video), so the demo home has a sample Apple Home camera, Garden, on its Cameras page once the switch is on; the permission prompt and its states are real. Signing needs the HomeKit capability on the App ID (`com.apple.developer.homekit` in `Config/Hearth.entitlements`).
