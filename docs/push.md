# Push to the iPhone app

iOS suspends Hearth's app soon after it leaves the screen, so on its own the app cannot change a Live Activity or post an alert when the garage closes twenty minutes later. With an Apple push key, the server does both through APNs:

- **Live Activities.** The app sends each garage Live Activity's push token to the server, which updates it as the door moves and ends it once the door is closed.
- **Alerts.** The doorbell, leaks and smoke, jammed locks, and (on servers with a monitor) doors left open reach the iPhone as notifications, following Settings, Alerts.

Apple only delivers pushes signed with the key of the developer who ships the App Store app, so a self-hosted server cannot sign its own. Without a key, the server sends each push through the relay instead: `HEARTH_PUSH_RELAY`, by default `https://hearth-kappa-six.vercel.app`, which holds the key. The relay sends only to the Hearth app's topics, refuses payloads over 4 KB, limits each address and device token, and never logs what a push says. Set `HEARTH_PUSH_RELAY=off` to keep pushes on your server; then the app keeps its activities itself, marks them as last seen after a few minutes, and ends garage activities a few minutes after it leaves the screen.

The server has to hear about a change to push it. A self-hosted server with its monitor running hears about every change from Home Assistant already, so it needs only the key. A serverless host such as Vercel runs no monitor, so Home Assistant has to call it: add the [automation below](#home-assistant).

## 1. Create an APNs key

1. Sign in to [developer.apple.com/account](https://developer.apple.com/account) and open **Certificates, Identifiers & Profiles**, then **Keys**.
2. Choose **+**. Name it (for example "Hearth push"), tick **Apple Push Notifications service (APNs)**, and choose **Configure**. Pick **Sandbox & Production** and **Team Scoped (All Topics)**, then **Save**.
3. Choose **Continue**, then **Register**, then **Download**. Apple lets you download the `.p8` file once; keep it somewhere safe.
4. Note the **Key ID** on that page, and your **Team ID** from **Membership details** (it is also at the top right of the portal).
5. Under **Identifiers**, check that the app ID (`com.zaintechsavvy.hearth`) has **Push Notifications** turned on.

## 2. Add the environment variables

| Variable | Value |
| --- | --- |
| `APNS_KEY` | The whole contents of the `.p8` file, from `-----BEGIN PRIVATE KEY-----` to `-----END PRIVATE KEY-----`. Newlines may be real or written as `\n`. |
| `APNS_KEY_ID` | The Key ID, 10 characters. |
| `APNS_TEAM_ID` | The Team ID, 10 characters. |
| `APNS_BUNDLE_ID` | Optional. The app's bundle ID; defaults to `com.zaintechsavvy.hearth`. |
| `HEARTH_PUSH_RELAY` | Optional, and only read without `APNS_KEY`. The Hearth that sends pushes for this one, or `off`. |
| `APNS_ENV` | Optional. `sandbox` or `production` sends every push to that APNs host. Leave it unset and each phone's token goes to the host its build registered with: Xcode debug builds use sandbox, TestFlight and the App Store use production. |

**On Vercel:** open the project, then **Settings**, **Environment Variables**. Add each variable for **Production** (and **Preview** if you use it), pasting the `.p8` contents into `APNS_KEY` as is. Mark them **Sensitive**. Then open **Deployments** and **Redeploy** the latest one, because variables apply only to new deployments.

**Self-hosted:** add them to the server's environment (`.env`, `compose.yml`, or the add-on options) and restart it.

Then open the iPhone app once so it registers again. It asks the server what it pushes, and stops posting its own copies of those alerts.

## 3. Home Assistant

Needed on serverless hosts; harmless on a self-hosted one, which just takes a fresh look sooner.

In Hearth, open **Settings**, **Connections**. Under **Instant updates**, copy the **Address** and the **Token**. The token names your home and is checked with a signature, so treat it like a password. It is derived from `BETTER_AUTH_SECRET` and stays the same until that changes.

Add to Home Assistant's `secrets.yaml`, with your token after `Bearer `:

```yaml
hearth_webhook_auth: "Bearer paste-the-token-here"
```

Add to `configuration.yaml`, with your Hearth address, then restart Home Assistant:

```yaml
rest_command:
  hearth_state:
    url: "https://hearth.example.com/api/v1/hooks/state"
    method: post
    headers:
      authorization: !secret hearth_webhook_auth
    content_type: "application/json"
    payload: '{"entity_id": {{ entity_id | tojson }}, "state": {{ state | tojson }}}'
    timeout: 10
```

Add this automation (**Settings**, **Automations & scenes**, **Create automation**, **Edit in YAML**). It sends every change to a garage door, door or gate cover, lock, door or window sensor, leak or smoke sensor, and doorbell event:

```yaml
alias: Tell Hearth about doors, locks, leaks and the doorbell
mode: queued
max: 25
triggers:
  - trigger: event
    event_type: state_changed
conditions:
  - condition: template
    value_template: >
      {% set new = trigger.event.data.new_state %}
      {% set old = trigger.event.data.old_state %}
      {% set dc = new.attributes.device_class | default('') if new else '' %}
      {{ new is not none and old is not none and new.state != old.state
         and new.state not in ['unknown']
         and (new.domain in ['lock', 'event']
              or (new.domain == 'cover' and dc in ['garage', 'door', 'gate'])
              or (new.domain == 'binary_sensor' and dc in ['door', 'garage_door', 'opening', 'window', 'moisture', 'smoke'])) }}
actions:
  - action: rest_command.hearth_state
    data:
      entity_id: "{{ trigger.event.data.entity_id }}"
      state: "{{ trigger.event.data.new_state.state }}"
```

To check it, open the garage and look at the automation's trace: the call should answer `200` (or `202` on a self-hosted server) with the Hearth device ids that follow that entity. A `401` means the token was copied wrong or `BETTER_AUTH_SECRET` changed.

## What the server sends

- **Live Activity updates** go to topic `<bundle id>.push-type.liveactivity` with `apns-push-type: liveactivity`. `content-state` matches `HearthActivity.ContentState` (`state`, `since`, `endsAt`, `moving`; dates in seconds since 2001, as ActivityKit decodes them), with a `stale-date` an hour out. A closed garage gets an `end` with a `dismissal-date` ten seconds later.
- **Alerts** go to the app's device tokens with `apns-push-type: alert`, carrying `deviceId`, `cameraId` and the notification category, so Close, View camera and the camera still work as they do for the app's own notifications.
- A token APNs reports as gone (`410`, `BadDeviceToken`) is forgotten.
- **Relayed pushes** go to `POST <relay>/api/v1/relay/apns` with `{ token, environment, type: "alert" | "liveactivity", payload, collapseId? }`. A deployment with `APNS_KEY` sends them with its own key and answers with APNs' status and `{ reason }`; one without answers `404`.

The code is in `src/lib/apns.ts`, `src/lib/apns-relay.ts`, `src/app/api/v1/relay/apns/route.ts`, `src/lib/live-activities.ts`, `src/app/api/v1/push/live-activity/route.ts` and `src/app/api/v1/hooks/state/route.ts`.
