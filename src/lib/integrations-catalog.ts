export const GROUPS = ["Smart home", "Cameras", "Music", "Assistant", "Everyday"] as const;

export type Platform = "web" | "apple";

/**
 * `icon` is a one-colour mark in `public/integrations/<file>` (default `<slug>.svg`) tinted with its brand colour;
 * `image` is a full-colour logo drawn as is; `glyph` is a Lucide icon for entries that are not a brand.
 */
export type CatalogLogo =
  | { kind: "icon"; slug: string; hex: string; file?: string }
  | { kind: "image"; src: string }
  | { kind: "glyph"; glyph: Glyph };

export type Glyph = "camera" | "doorbell" | "announce" | "speakers" | "calendar" | "weather" | "transit" | "voice";

export interface CatalogIntegration {
  slug: string;
  name: string;
  group: (typeof GROUPS)[number];
  summary: string;
  platforms: Platform[];
  does: string[];
  connect: Step[];
  logo: CatalogLogo;
  resources: Resource[];
  shot?: Shot;
}

export interface Shot {
  src: string;
  alt: string;
  width: number;
  height: number;
  /** Already inside a device frame with see-through corners, so it gets no card border. */
  framed?: true;
}

/** A setup step, with a picture of the Hearth screen it happens on when there is one. */
export type Step = string | { text: string; shot: Shot };

export interface Resource {
  label: string;
  href: string;
}

const BOTH: Platform[] = ["web", "apple"];
const APPLE: Platform[] = ["apple"];

const HOME_ASSISTANT: CatalogLogo = { kind: "icon", slug: "homeassistant", hex: "18BCF2" };
const APPLE_LOGO: CatalogLogo = { kind: "icon", slug: "apple", hex: "000000" };

const THERMOSTAT: Shot = { src: "/landing/iphone-thermostat.webp", alt: "The living room thermostat full screen on an iPhone, heating to 22 degrees", width: 723, height: 1502 };
const ASK: Shot = { src: "/landing/iphone-ask.webp", alt: "Ask Hearth on an iPhone, turning the ceiling fan on, off and back on", width: 723, height: 1502 };

const CONNECT_HOME_ASSISTANT = "Connect Home Assistant first: Settings, Connections, Add, then Home Assistant.";

export const CATALOG: CatalogIntegration[] = [
  {
    slug: "home-assistant", name: "Home Assistant", group: "Smart home", logo: HOME_ASSISTANT, platforms: BOTH,
    shot: { src: "/integrations/shots/home-assistant.webp", alt: "Home Assistant lights, fans, plugs, doors and a leak sensor as tiles on the Hearth dashboard", width: 1812, height: 620 },
    resources: [{ label: "Hearth pairing guide", href: "/guide#connect" }, { label: "Long-lived access tokens", href: "https://www.home-assistant.io/docs/authentication/" }, { label: "Install Home Assistant", href: "https://www.home-assistant.io/installation/" }, { label: "Home Assistant website", href: "https://www.home-assistant.io" }],
    summary: "The devices, rooms, and history in the Home Assistant you already run.",
    does: [
      "Lights, switches, fans, climate, locks, covers, vacuums, alarm panels, and sensors on one grid",
      "Changes made anywhere, including at the switch on the wall, show up live",
      "Your Home Assistant areas become rooms",
      "Activity merges its logbook with Hearth's, with who made each change",
    ],
    connect: [
      "In Home Assistant, open your profile, then Security, then Create token.",
      { text: "In Hearth, open Settings, then Connections, then Add, and choose Home Assistant.", shot: { src: "/integrations/shots/home-assistant-step-2.webp", alt: "The Add a connection dialog with Home Assistant selected", width: 880, height: 1023 } },
      { text: "Enter a name, its address (such as http://homeassistant.local:8123), and the long-lived access token, then Connect.", shot: { src: "/integrations/shots/home-assistant-step-3.webp", alt: "The Home Assistant form with its address and a long-lived access token, ready to connect", width: 880, height: 753 } },
    ],
  },
  {
    slug: "matter", name: "Matter", group: "Smart home", logo: { kind: "icon", slug: "matter", hex: "000000", file: "matter.png" }, platforms: BOTH,
    resources: [{ label: "Matter in Home Assistant", href: "https://www.home-assistant.io/integrations/matter/" }, { label: "Matter Server on GitHub", href: "https://github.com/home-assistant-libs/python-matter-server" }, { label: "About Matter", href: "https://csa-iot.org/all-solutions/matter/" }],
    summary: "Matter devices straight from a Matter Server, without going through Home Assistant.",
    does: [
      "Lights with colour and dimming, plugs, fans, thermostats, locks, and blinds",
      "Door, leak, motion, temperature, humidity, and battery readings",
      "Pair a new device with its code, on the web",
      "Live changes as soon as a device reports them",
    ],
    connect: [
      "Run a Matter Server. The Home Assistant Matter add-on runs one; open port 5580 in its configuration.",
      { text: "In Hearth, open Settings, then Connections, then Add, and choose Matter server.", shot: { src: "/integrations/shots/matter-step-2.webp", alt: "The Add a connection dialog with Matter server selected", width: 880, height: 1023 } },
      { text: "Enter its address, such as ws://homeassistant.local:5580/ws.", shot: { src: "/integrations/shots/matter-step-3.webp", alt: "The Matter server address filled in", width: 880, height: 679 } },
      "To add a device, choose Pair device on the Matter row and paste its pairing code. Connect Matter or Home Assistant, not both, or devices show twice.",
    ],
  },
  {
    slug: "apple-home", name: "Apple Home", group: "Smart home", logo: APPLE_LOGO, platforms: APPLE, shot: THERMOSTAT,
    resources: [{ label: "Home app user guide", href: "https://support.apple.com/guide/iphone/intro-to-home-iph2bbd4efc0/ios" }, { label: "Apple Home", href: "https://www.apple.com/home-app/" }],
    summary: "Devices from the Home app, read on each iPhone or iPad through its own Apple Account.",
    does: [
      "Lights, switches, outlets, fans, locks, garage doors, blinds, and thermostats",
      "Temperature, humidity, contact, motion, leak, and smoke sensors",
      "Choose which devices Hearth shows",
      "The server never sees these devices",
    ],
    connect: [
      "In the iPhone or iPad app, open Settings, then Apple Home.",
      "Turn on Show Apple Home Devices and allow access when iOS asks.",
      "Use Choose Devices to pick what appears.",
    ],
  },
  {
    slug: "home-assistant-lists", name: "Home Assistant lists", group: "Smart home", logo: HOME_ASSISTANT, platforms: BOTH,
    shot: { src: "/integrations/shots/home-assistant-lists.webp", alt: "A shopping list tile with milk, eggs and coffee beans, and bread checked off", width: 620, height: 918 },
    resources: [{ label: "To-do lists in Home Assistant", href: "https://www.home-assistant.io/integrations/todo/" }, { label: "Shopping list integration", href: "https://www.home-assistant.io/integrations/shopping_list/" }],
    summary: "A shared shopping or to-do list from Home Assistant, on a tile anyone can add to.",
    does: [
      "Shows the items on any Home Assistant to-do list",
      "Add, check off, and remove items, as far as the list allows",
      "Clear everything that is done in one go in the app",
    ],
    connect: [
      CONNECT_HOME_ASSISTANT,
      { text: "On the dashboard, choose Add tile, then Shopping list, and pick the list.", shot: { src: "/integrations/shots/home-assistant-lists-step-2.webp", alt: "Choosing the shopping list for the tile", width: 1280, height: 539 } },
    ],
  },
  {
    slug: "announcements", name: "Announcements", group: "Smart home", logo: { kind: "glyph", glyph: "announce" }, platforms: BOTH,
    shot: { src: "/integrations/shots/announcements.webp", alt: "The Announce tile with a message box, quick phrases and speakers to pick", width: 620, height: 620 },
    resources: [{ label: "Text-to-speech in Home Assistant", href: "https://www.home-assistant.io/integrations/tts/" }, { label: "Media players in Home Assistant", href: "https://www.home-assistant.io/integrations/media_player/" }],
    summary: "Type a message and the speakers in your home say it out loud.",
    does: [
      "Say anything up to 300 characters",
      "Quick phrases such as Dinner is ready and Time to go",
      "Pick one speaker or several",
    ],
    connect: [
      CONNECT_HOME_ASSISTANT,
      "Set up a text-to-speech service in Home Assistant.",
      { text: "On the dashboard, choose Add tile, then Announce.", shot: { src: "/integrations/shots/announcements-step-3.webp", alt: "The Household section of Add tile with Announce highlighted", width: 1280, height: 925 } },
    ],
  },
  {
    slug: "frigate", name: "Frigate", group: "Cameras", logo: { kind: "icon", slug: "frigate", hex: "000000" }, platforms: BOTH,
    resources: [{ label: "Frigate documentation", href: "https://docs.frigate.video" }, { label: "Frigate authentication", href: "https://docs.frigate.video/configuration/authentication" }, { label: "Frigate website", href: "https://frigate.video" }],
    summary: "Live cameras and what they detected, from a Frigate NVR.",
    does: [
      "Every camera Frigate knows about, live through its go2rtc",
      "Snapshots of each camera",
      "A list of detections you can narrow to people, cars, animals, or packages, each with its clip or snapshot",
    ],
    connect: [
      { text: "In Hearth, open Settings, then Connections, then Add, and choose Frigate.", shot: { src: "/integrations/shots/frigate-step-1.webp", alt: "The Add a connection dialog with Frigate selected", width: 880, height: 1023 } },
      { text: "Enter its address, such as http://frigate.local:5000. Port 5000 needs no sign in.", shot: { src: "/integrations/shots/frigate-step-2.webp", alt: "Frigate's name and address on port 5000", width: 880, height: 458 } },
      { text: "On the authenticated port, usually 8971, add a username and password or a token, then Connect.", shot: { src: "/integrations/shots/frigate-step-3.webp", alt: "Frigate on its authenticated port with a username and password", width: 880, height: 1045 } },
    ],
  },
  {
    slug: "rtsp-cameras", name: "RTSP cameras", group: "Cameras", logo: { kind: "glyph", glyph: "camera" }, platforms: BOTH,
    shot: { src: "/integrations/shots/rtsp-cameras.webp", alt: "A backyard camera tile refreshing a snapshot every 30 seconds", width: 1216, height: 918 },
    resources: [{ label: "go2rtc on GitHub", href: "https://github.com/AlexxIT/go2rtc" }, { label: "Generic Camera in Home Assistant", href: "https://www.home-assistant.io/integrations/generic/" }],
    summary: "Any camera with an RTSP stream, played through Home Assistant or your own go2rtc relay.",
    does: [
      "Add a camera by its RTSP address",
      "With Home Assistant connected, Hearth adds it there as a Generic Camera and streams it through Home Assistant",
      "Without it, the stream goes through a go2rtc relay you run",
      "Camera passwords are stored encrypted",
    ],
    connect: [
      { text: "In Hearth, open Settings, then Cameras, then Add.", shot: { src: "/integrations/shots/rtsp-cameras-step-1.webp", alt: "The empty Add a camera dialog", width: 880, height: 1173 } },
      { text: "Enter a name and the RTSP address, with the username and password in their own fields.", shot: { src: "/integrations/shots/rtsp-cameras-step-2.webp", alt: "Add a camera filled in with a name, an RTSP address, a username and a password", width: 880, height: 1173 } },
      "Choose whether to stream it through Home Assistant or a go2rtc relay, then Add camera.",
      { text: "Put it on the dashboard with Add tile, then Camera.", shot: { src: "/integrations/shots/rtsp-cameras-step-4.webp", alt: "Choosing a camera and a layout for its tile", width: 1280, height: 1628 } },
    ],
  },
  {
    slug: "home-assistant-cameras", name: "Home Assistant cameras", group: "Cameras", logo: HOME_ASSISTANT, platforms: BOTH,
    shot: { src: "/integrations/shots/home-assistant-cameras.webp", alt: "A front door camera tile showing a live picture", width: 1216, height: 620 },
    resources: [{ label: "Cameras in Home Assistant", href: "https://www.home-assistant.io/integrations/camera/" }, { label: "go2rtc in Home Assistant", href: "https://www.home-assistant.io/integrations/go2rtc/" }],
    summary: "Every camera in Home Assistant, live on a tile.",
    does: [
      "Low latency live view, falling back to slower streams or stills when needed",
      "Two-way audio on cameras that support it",
      "Snapshot mode that refreshes stills and plays live when tapped",
      "A full screen view with the controls nearby",
    ],
    connect: [
      CONNECT_HOME_ASSISTANT,
      { text: "On the dashboard, choose Add tile, then Camera, and pick the camera.", shot: { src: "/integrations/shots/rtsp-cameras-step-4.webp", alt: "Choosing a camera and a layout for its tile", width: 1280, height: 1628 } },
    ],
  },
  {
    slug: "apple-home-cameras", name: "Apple Home cameras", group: "Cameras", logo: APPLE_LOGO, platforms: APPLE,
    shot: { src: "/integrations/shots/apple-home-cameras.webp", alt: "An Apple Home camera full screen on an iPad", width: 1600, height: 1226, framed: true },
    resources: [{ label: "Home app user guide", href: "https://support.apple.com/guide/iphone/intro-to-home-iph2bbd4efc0/ios" }, { label: "Apple Home", href: "https://www.apple.com/home-app/" }],
    summary: "Live views of the cameras in your Apple Homes, in the iPhone and iPad app.",
    does: [
      "Live streams and snapshots of every Apple Home camera",
      "Put them on any page",
      "Apple Home doorbell rings bring up the ring screen",
      "Streams pause while the wall tablet rests",
    ],
    connect: [
      "In the iPhone or iPad app, open Settings, then Apple Home.",
      "Turn on Show Apple Home Cameras. Only that device sees them, through its own Apple Account.",
    ],
  },
  {
    slug: "doorbells", name: "Doorbells", group: "Cameras", logo: { kind: "glyph", glyph: "doorbell" }, platforms: BOTH,
    shot: { src: "/integrations/shots/doorbells.webp", alt: "The full screen At the door view with the front door camera and Listen, Talk and Close", width: 1920, height: 1290 },
    resources: [{ label: "Event entities in Home Assistant", href: "https://www.home-assistant.io/integrations/event/" }, { label: "Matter in Home Assistant", href: "https://www.home-assistant.io/integrations/matter/" }, { label: "Home Assistant automations", href: "https://www.home-assistant.io/docs/automation/" }],
    summary: "A ring takes over the screen with the camera at the door.",
    does: [
      "Works with Home Assistant doorbell events, Matter doorbell buttons, and Apple Home doorbells in the app",
      "A ring wakes a resting wall tablet and plays the doorbell's camera, with Listen and Talk",
      "Keeps a picture of each ring for 30 days, alongside the ring in Activity",
      "Doorbell alerts on this device, and a Live Activity on iPhone",
    ],
    connect: [
      "Connect the doorbell's source: Home Assistant, a Matter Server, or Apple Home in the app.",
      { text: "On the dashboard, choose Add tile, then Doorbell.", shot: { src: "/integrations/shots/doorbells-step-2.webp", alt: "Choosing the doorbell for the tile", width: 1280, height: 539 } },
      { text: "Choose the camera at the door in the tile's Customize.", shot: { src: "/integrations/shots/doorbells-step-3.webp", alt: "The doorbell's Customize menu with the front door camera chosen", width: 1140, height: 742 } },
    ],
  },
  {
    slug: "spotify", name: "Spotify", group: "Music", logo: { kind: "icon", slug: "spotify", hex: "1ED760" }, platforms: BOTH,
    shot: { src: "/integrations/shots/spotify.webp", alt: "The music player on an iPad wall tablet, playing Me + You by The Kid LAROI on the living room speaker", width: 1600, height: 1226, framed: true },
    resources: [{ label: "Spotify developer dashboard", href: "https://developer.spotify.com/dashboard" }, { label: "Spotify Web API", href: "https://developer.spotify.com/documentation/web-api" }, { label: "Spotify Connect", href: "https://support.spotify.com/us/article/spotify-connect/" }],
    summary: "Your Spotify library in the music player, on any Spotify Connect speaker.",
    does: [
      "Playlists, albums, and recent plays in the player's library",
      "Search, and see and add to the queue",
      "Play on Spotify Connect speakers and move playback between them",
      "Playing needs Spotify Premium",
    ],
    connect: [
      { text: "In Hearth, open Settings, then Spotify. In the app it is under Connections.", shot: { src: "/integrations/shots/spotify-step-1.webp", alt: "Settings, Spotify, with the Redirect URI to copy into the Spotify app", width: 1444, height: 559 } },
      "Create an app in the Spotify developer dashboard, tick Web API, and add the Redirect URI Hearth shows.",
      { text: "Paste the app's Client ID into Hearth. No client secret is needed.", shot: { src: "/integrations/shots/spotify-step-3.webp", alt: "The Client ID pasted into Hearth", width: 1444, height: 409 } },
      { text: "Choose Connect Spotify and agree when Spotify asks.", shot: { src: "/integrations/shots/spotify-step-4.webp", alt: "The Save and connect Spotify button", width: 1444, height: 280 } },
    ],
  },
  {
    slug: "jellyfin", name: "Jellyfin", group: "Music", logo: { kind: "icon", slug: "jellyfin", hex: "00A4DC" }, platforms: BOTH,
    resources: [{ label: "Jellyfin documentation", href: "https://jellyfin.org/docs/" }, { label: "Jellyfin users", href: "https://jellyfin.org/docs/general/server/users/" }, { label: "Jellyfin website", href: "https://jellyfin.org" }],
    summary: "The music on your own Jellyfin server, played on the speakers in your home.",
    does: [
      "Browse albums, artists, and playlists",
      "Search your library",
      "Play on any speaker that can play from an address, with shuffle",
    ],
    connect: [
      "In Jellyfin, open the Dashboard, then API Keys, and add one for Hearth. Or use your username and password.",
      { text: "In Hearth, open Settings, then Connections, then Add, and choose Jellyfin.", shot: { src: "/integrations/shots/jellyfin-step-2.webp", alt: "The Add a connection dialog with Jellyfin selected", width: 880, height: 1023 } },
      { text: "Enter its address, such as http://jellyfin.local:8096, and the key or your sign in, then Connect.", shot: { src: "/integrations/shots/jellyfin-step-3.webp", alt: "The Jellyfin address with an API key", width: 880, height: 907 } },
    ],
  },
  {
    slug: "music-assistant", name: "Music Assistant", group: "Music", logo: { kind: "image", src: "/integrations/music-assistant.png" }, platforms: BOTH,
    resources: [{ label: "Music Assistant in Home Assistant", href: "https://www.home-assistant.io/integrations/music_assistant/" }, { label: "Music Assistant website", href: "https://www.music-assistant.io" }],
    summary: "Music Assistant's library and players, found through Home Assistant.",
    does: [
      "Browse folders, playlists, albums, and artists",
      "Search tracks, artists, albums, and playlists",
      "Play on Music Assistant's players and see what is queued",
    ],
    connect: [
      "Set up Music Assistant in Home Assistant.",
      CONNECT_HOME_ASSISTANT,
      "Hearth finds Music Assistant on its own; there is nothing else to add.",
    ],
  },
  {
    slug: "speaker-groups", name: "Speaker groups", group: "Music", logo: { kind: "glyph", glyph: "speakers" }, platforms: BOTH,
    shot: { src: "/integrations/shots/speaker-groups.webp", alt: "The music player with the speaker picker open, playing on two speakers with a volume for each", width: 2560, height: 1720 },
    resources: [{ label: "Media players in Home Assistant", href: "https://www.home-assistant.io/integrations/media_player/" }, { label: "Music Assistant", href: "https://www.music-assistant.io" }],
    summary: "Play the same thing on several speakers at once.",
    does: [
      "Add speakers to the group from the speaker picker",
      "See which speakers are playing together",
      "Move the music to another room",
    ],
    connect: [
      CONNECT_HOME_ASSISTANT,
      "Grouping works on any Home Assistant speaker that supports it; open the speaker picker in the music player.",
    ],
  },
  {
    slug: "google-cast", name: "Google Cast speakers", group: "Music", logo: { kind: "icon", slug: "googlecast", hex: "4285F4" }, platforms: BOTH,
    shot: { src: "/integrations/shots/google-cast.webp", alt: "The Play on picker offering to move the music to a Google speaker in the bedroom", width: 1347, height: 796 },
    resources: [{ label: "Spotcast on GitHub", href: "https://github.com/fondberg/spotcast" }, { label: "Google Assistant SDK in Home Assistant", href: "https://www.home-assistant.io/integrations/google_assistant_sdk/" }, { label: "Google Cast in Home Assistant", href: "https://www.home-assistant.io/integrations/cast/" }],
    summary: "Start Spotify on an idle Google speaker in one tap.",
    does: [
      "Wakes a Google Cast speaker that Spotify cannot see until something casts to it",
      "Plays your music or liked songs, or moves what is playing there",
      "Falls back to asking Google to play on a speaker by its Google Home name",
    ],
    connect: [
      "Connect Spotify and Home Assistant in Hearth.",
      "In Home Assistant, add Spotcast from HACS, or set up the Google Assistant SDK integration.",
      "The steps are in Settings, then Spotify, under Google speakers.",
    ],
  },
  {
    slug: "apple-intelligence", name: "Apple Intelligence", group: "Assistant", logo: APPLE_LOGO, platforms: APPLE, shot: ASK,
    resources: [{ label: "Get started with Apple Intelligence", href: "https://support.apple.com/en-us/121115" }, { label: "Apple Intelligence", href: "https://www.apple.com/apple-intelligence/" }],
    summary: "Ask Hearth runs on the device with Apple's own model.",
    does: [
      "Type what you want and it happens on your devices",
      "Answers questions about the home without leaving the device",
      "Follows along: turn it off, then back on",
      "Unlocking and opening wait for you to confirm",
    ],
    connect: [
      "Turn on Apple Intelligence in iOS Settings on a device that supports it.",
      "Open Ask Hearth: a tab on iPhone, or the floating button on iPad.",
    ],
  },
  {
    slug: "on-device-voice", name: "On-device voice", group: "Assistant", logo: { kind: "glyph", glyph: "voice" }, platforms: APPLE,
    resources: [{ label: "Get started with Apple Intelligence", href: "https://support.apple.com/en-us/121115" }, { label: "Use Siri on iPhone", href: "https://support.apple.com/guide/iphone/use-siri-iph83aad8922/ios" }],
    summary: "Speak to Ask Hearth, with speech recognised on the device.",
    does: [
      "Say what you want instead of typing it",
      "Speech is turned into words on the device, not sent away",
      "Works with Ask Hearth wherever it opens, including the wall tablet",
    ],
    connect: [
      "Open Ask Hearth in the iPhone or iPad app and tap the microphone.",
      "Allow speech recognition when iOS asks.",
    ],
  },
  {
    slug: "calendars", name: "Calendars", group: "Everyday", logo: { kind: "glyph", glyph: "calendar" }, platforms: BOTH,
    resources: [{ label: "Google Calendar secret address", href: "https://support.google.com/calendar/answer/37648" }, { label: "Share an iCloud calendar", href: "https://support.apple.com/guide/icloud/share-a-calendar-mm6b1a9479/icloud" }],
    summary: "Google, Apple, and Outlook calendars on a tile, through their secret iCal address.",
    does: [
      "Shows upcoming events on a calendar tile",
      "A colour for each calendar",
      "Read only; calendar addresses are stored encrypted",
    ],
    connect: [
      "In Google Calendar on a computer, open Settings, choose the calendar, then Integrate calendar, and copy the Secret address in iCal format. Apple and Outlook webcal:// links work too.",
      { text: "In Hearth, open Settings, then Calendars, then Add a calendar.", shot: { src: "/integrations/shots/calendars-step-2.webp", alt: "The empty Add a calendar dialog with Google Calendar instructions", width: 880, height: 1170 } },
      { text: "Enter a name, paste the address, pick a colour, then Add calendar.", shot: { src: "/integrations/shots/calendars-step-3.webp", alt: "Add a calendar filled in with a name, an iCal address and a colour", width: 880, height: 1170 } },
    ],
  },
  {
    slug: "weather", name: "Weather", group: "Everyday", logo: { kind: "glyph", glyph: "weather" }, platforms: BOTH,
    shot: { src: "/integrations/shots/weather.webp", alt: "A weather tile with today's conditions and the week ahead", width: 1216, height: 620 },
    resources: [{ label: "Open-Meteo", href: "https://open-meteo.com" }, { label: "Open-Meteo API documentation", href: "https://open-meteo.com/en/docs" }],
    summary: "Now and the days ahead for any city, from Open-Meteo.",
    does: [
      "Current conditions on a tile",
      "The next hours and this week",
      "Celsius or Fahrenheit",
      "No account or key needed",
    ],
    connect: [
      { text: "On the dashboard, choose Add tile, then Weather.", shot: { src: "/integrations/shots/weather-step-1.webp", alt: "The Everyday section of Add tile with Weather highlighted", width: 1280, height: 688 } },
      { text: "Search for a city and pick your units.", shot: { src: "/integrations/shots/weather-step-2.webp", alt: "Searching for a city and choosing Celsius", width: 1280, height: 1221 } },
    ],
  },
  {
    slug: "immich", name: "Immich", group: "Everyday", logo: { kind: "icon", slug: "immich", hex: "4250AF" }, platforms: BOTH,
    shot: { src: "/integrations/shots/immich.webp", alt: "Wall tablet settings resting on photos from an Immich album", width: 1352, height: 1880 },
    resources: [{ label: "Immich documentation", href: "https://immich.app/docs/overview/introduction" }, { label: "Immich sharing and albums", href: "https://immich.app/docs/features/sharing" }, { label: "Immich website", href: "https://immich.app" }],
    summary: "An album from your Immich server as the wall tablet's resting screen.",
    does: [
      "Photos from one album, with videos skipped",
      "Choose how long each photo stays",
      "Show the clock over the photos, and keep them on at night",
    ],
    connect: [
      "In Immich, open Account settings, then API keys, and make one with album.read and asset.view.",
      { text: "In Hearth on the web, open Settings, then Wall tablet. Set Rest on to Photos and Photos from to Immich album.", shot: { src: "/integrations/shots/immich-step-2.webp", alt: "Rest on set to Photos and Photos from set to Immich album", width: 1352, height: 723 } },
      { text: "Enter the Immich address, the API key, and the album's address, then Connect album.", shot: { src: "/integrations/shots/immich-step-3.webp", alt: "The Immich address, API key and album address, ready to connect", width: 1352, height: 1052 } },
    ],
  },
  {
    slug: "transit", name: "Transit", group: "Everyday", logo: { kind: "glyph", glyph: "transit" }, platforms: BOTH,
    shot: { src: "/integrations/shots/transit.webp", alt: "A departures tile with the next buses and trains from three stops", width: 620, height: 620 },
    resources: [{ label: "Transitland", href: "https://www.transit.land" }, { label: "Transitland documentation", href: "https://www.transit.land/documentation" }],
    summary: "The next buses and trains from stops near home, from Transitland.",
    does: [
      "Up to four stops on a Departures tile",
      "Live times, delays, cancellations, and route colours",
      "Find stops by name or near home",
      "Try it with sample times before adding a key",
    ],
    connect: [
      "Sign up at transit.land and copy the API key from your account.",
      { text: "In Hearth on the web, choose Add tile, then Departures, then Choose your stops.", shot: { src: "/integrations/shots/transit-step-2.webp", alt: "The Connect Transitland dialog with the API key field and Try sample times", width: 880, height: 740 } },
      { text: "Paste the key, then find your stops.", shot: { src: "/integrations/shots/transit-step-3.webp", alt: "The Transitland API key pasted in", width: 880, height: 740 } },
    ],
  },
];

export function findIntegration(slug: string) {
  return CATALOG.find(item => item.slug === slug);
}

export function worksOn({ platforms }: CatalogIntegration) {
  return platforms.includes("web") ? "the web, iPhone, and iPad" : "iPhone and iPad";
}
