# Submitting Hearth to the App Store

Everything App Store Connect asks for, for version 1.0 (build 1) of the iPhone and iPad app.

## URLs

| Field | Value |
| --- | --- |
| Privacy Policy URL | https://hearth-kappa-six.vercel.app/privacy |
| Support URL | https://github.com/zaintechsavvy/hearth/issues |
| Marketing URL (optional) | https://hearth-kappa-six.vercel.app |

## Decide before submitting: the default server

`AppModel.defaultServer` is `https://hearth-kappa-six.vercel.app`, the owner's own Vercel deployment. Anyone who signs up in the app without changing the address creates an account on that server, which makes its operator responsible for the data in it, and is why the privacy label below declares data as collected. Choose one before submitting:

- **Keep it** as a public hosted Hearth. The label and privacy policy already describe it. Leave sign up open (`DISABLE_SIGNUP` unset), keep the Vercel and Neon plans able to carry strangers' homes, and be ready to answer deletion requests.
- **Make it a demo only.** Set `DISABLE_SIGNUP=true` on that deployment so the app can only sign in to a server its owner runs. The label could then say no data is collected, since the developer would hold none, but App Review must still be able to sign in, so the review account below has to live somewhere.

## App information

- **Name:** Hearth
- **Subtitle (30):** A calm home dashboard
- **Category:** Lifestyle (secondary: Utilities)
- **Age rating:** 4+ (no objectionable content; the app has no unrestricted web access or user-to-user chat)
- **Price:** Free

**Promotional text (170):**
Your whole home on one calm screen: lights, climate, locks, cameras and music, with a wall tablet mode that rests on a clock and wakes when you walk up.

**Description:**

> Hearth is a calm dashboard for your home, made for an iPhone in your pocket and an iPad on the wall.
>
> Lights, thermostats, locks, garage doors, blinds, fans and sensors sit on tiles you arrange yourself. Hold a tile to dim, tap to toggle, and open any tile full screen for every control. Cameras stream live, with Picture in Picture, and the doorbell rings on every screen.
>
> Turn an iPad into a wall tablet: the screen stays on, rests on a large clock or your photos, can dim to red at night, and wakes on Home when you touch it, when someone walks up, or when the doorbell rings.
>
> Ask Hearth in your own words to turn things off, set the temperature, play the next song or check the doors, and follow up as you would in a conversation. On devices with Apple Intelligence the answer is worked out on the device, and what you say aloud is turned into text on the device too.
>
> Hearth works with your Apple Home directly, and with a Hearth server you run yourself for Home Assistant, Matter, Frigate cameras, Jellyfin, Spotify and more. Opening the home always asks you first: hold the tile or enter your PIN.
>
> No server yet? Tap Try the demo home to explore every screen with a sample house.
>
> Hearth is open source under the MIT license, with no ads, analytics or tracking.

**Keywords (100):** home,dashboard,smart home,homekit,home assistant,wall tablet,thermostat,lights,cameras,matter

## App Review information

**Sign-in required:** Yes, for a real home; no, for the demo.

**Demo account:** `REVIEW_EMAIL` / `REVIEW_PASSWORD` on server `https://hearth-kappa-six.vercel.app` (create this account with the demo home connected before submitting, and fill it in here and in App Store Connect).

**Notes for the reviewer:**

> Hearth controls a smart home. To try it with no hardware, tap "Try the demo home" on the first screen: every screen works offline against a sample house, and nothing is sent anywhere. To see a signed-in account, tap Sign in and use the demo account above; it is connected to the same sample house.
>
> Background audio: the audio background mode exists so a live camera keeps playing in Picture in Picture when you leave the app. Open Cameras, open a camera full screen, and tap Picture in Picture. Hearth plays nothing else in the background.
>
> HomeKit: Settings > Apple Home lets the app show and control the accessories and cameras in your Apple Home, talking to your home hub directly from the device. Nothing from HomeKit is sent to a Hearth server.
>
> Camera: only used when "Wake on approach" is turned on in the iPad's wall tablet settings, to notice someone walking up to a resting wall tablet. Frames are analysed on the device and never stored or sent.
>
> Microphone and speech recognition: only while the person holds the microphone in Ask Hearth; speech is transcribed on the device. Ask Hearth answers on the device with Apple's Foundation Models where Apple Intelligence is available. Otherwise the typed or transcribed question goes to the person's own Hearth server, which forwards it to the AI provider they configured.
>
> Unlocking doors, opening the garage and disarming the alarm always need a hold or a PIN, and can never be done by an automation, a scene or Ask Hearth.
>
> Account deletion: Settings, tap the account at the top, then Delete Account.

## App Privacy questionnaire

Matches `Hearth/PrivacyInfo.xcprivacy`. It describes accounts on the default server, which the developer operates (see the decision above). A self-hosted server is run by the person who installs it.

**Do you or your third-party partners collect data from this app?** Yes.

| Data type | Collected for | Linked to the user | Used for tracking |
| --- | --- | --- | --- |
| Contact Info > Name | App Functionality | Yes | No |
| Contact Info > Email Address | App Functionality | Yes | No |
| User Content > Photos or Videos | App Functionality | Yes | No |
| User Content > Other User Content | App Functionality | Yes | No |

What each covers:

- **Name, Email Address:** entered when creating an account; used to sign in and to show who did what in Activity.
- **Photos or Videos:** a photo chosen as the dashboard background is uploaded so every device signed in to the account shows it. Doorbell snapshots that the server keeps for 30 days come from the person's own cameras, not from the device.
- **Other User Content:** the home layout, rooms, scenes, automations, reminders, household widgets (notes, Wi-Fi, medications and so on), the weather city, activity history and questions sent to Ask Hearth when it cannot answer on the device.

Not collected: audio (speech is transcribed on the device and only the text is used), HomeKit data (stays on the device), camera frames for Wake on approach (on the device), location (the app never reads it; the weather city is typed), contacts, health, financial info, browsing or search history, identifiers for advertising, usage data, diagnostics. The app contains no analytics, crash reporting, advertising or tracking SDKs. The APNs device token is stored so the server can send alerts; it is not used for anything else.

**Tracking:** No. `NSPrivacyTracking` is false and there are no tracking domains.

### Required reason APIs declared

| Category | Reason | Why |
| --- | --- | --- |
| UserDefaults | CA92.1 | Settings the app reads and writes for itself (theme, tile style, wall tablet). |
| UserDefaults | 1C8F.1 | The App Group suite that shares the server address and last home snapshot with the notification extension. |
| System boot time | 35F9.1 | `ProcessInfo.systemUptime` in `LevelPan` measures how long a finger has rested on a slider before it starts sliding. |

The notification service extension compiles the shared `Core` sources, so it ships its own manifest with the same API reasons and no collected data.

## Screenshots

Raw simulator captures of the demo home on iOS 27 (the app is dark only), Lake background, Frosted tiles at 15% opacity, status bar at 9:41. App Store Connect adds no device frame; do not add one.

**iPhone 6.9" (1320 × 2868), in `appstore/`:**

1. `iphone-1-home.png` — Home
2. `iphone-2-thermostat.png` — Thermostat full screen
3. `iphone-3-ask-hearth.png` — Ask Hearth
4. `iphone-4-music.png` — Music player
5. `iphone-5-settings.png` — Settings

**iPad 13" (2752 × 2064 landscape, 2064 × 2752 portrait), in `appstore/`:**

1. `ipad-1-wall-landscape.png` — Wall tablet dashboard, landscape
2. `ipad-2-wall-portrait.png` — Wall tablet dashboard, portrait
3. `ipad-3-resting-clock.png` — Resting clock
4. `ipad-4-cameras.png` — Cameras

## Archive, TestFlight, submit

1. In Certificates, Identifiers & Profiles, confirm the App IDs `com.zaintechsavvy.hearth` and `.notification-service` have App Groups (`group.com.zaintechsavvy.hearth`), and the app has HomeKit, Push Notifications and Time Sensitive Notifications.
2. Create the app in App Store Connect with bundle ID `com.zaintechsavvy.hearth` and SKU `hearth-ios`.
3. Bump `CURRENT_PROJECT_VERSION` for every target (keep them equal) before each new upload; bump `MARKETING_VERSION` for each release.
4. In Xcode, choose Any iOS Device, then Product > Archive. Automatic signing switches `aps-environment` to production for distribution.
5. In the Organizer, Validate App, then Distribute App > App Store Connect > Upload.
6. In App Store Connect, wait for processing, answer the export compliance question (already answered by `ITSAppUsesNonExemptEncryption = NO`), and add the build to an internal TestFlight group.
7. Test on a real iPhone and iPad: sign in, the demo home, push alerts with the production APNs key on the server, HomeKit and Picture in Picture.
8. Fill in the fields above, the App Privacy answers, the age rating and the screenshots, then attach the build and Submit for Review.
