export const GROUPS = ["Smart home", "Cameras", "Music", "Assistant", "Everyday"] as const;

export type Platform = "web" | "apple";

/** `icon` is a Simple Icons SVG in `public/integrations/<slug>.svg` with its brand colour; brands Simple Icons lacks get a lettermark. */
export type CatalogLogo = { kind: "icon"; slug: string; hex: string } | { kind: "letters"; letters?: string };

export interface CatalogIntegration {
  slug: string;
  name: string;
  group: (typeof GROUPS)[number];
  summary: string;
  platforms: Platform[];
  does: string[];
  connect: string[];
  logo: CatalogLogo;
  site?: string;
  guide?: { href: string; label: string };
  shot?: { src: string; alt: string };
}

const BOTH: Platform[] = ["web", "apple"];
const APPLE: Platform[] = ["apple"];

const HOME_ASSISTANT: CatalogLogo = { kind: "icon", slug: "homeassistant", hex: "18BCF2" };
const APPLE_LOGO: CatalogLogo = { kind: "icon", slug: "apple", hex: "000000" };
const PAIR = { href: "/guide#connect", label: "Pairing guide" };

const THERMOSTAT = { src: "/landing/iphone-thermostat.webp", alt: "The living room thermostat full screen on an iPhone, heating to 22 degrees" };
const PLAYER = { src: "/landing/iphone-player.webp", alt: "The music player on an iPhone, playing on the living room speaker" };
const ASK = { src: "/landing/iphone-ask.webp", alt: "Ask Hearth on an iPhone, turning the ceiling fan on, off and back on" };

const CONNECT_HOME_ASSISTANT = "Connect Home Assistant first: Settings, Connections, Add, then Home Assistant.";

const PROVIDER_DOES = [
  "Answers Ask Hearth in the iPhone and iPad app when the device cannot answer on its own",
  "Turns devices on and off, sets levels, and runs scenes through the same commands as a tap",
  "Can only reach the devices of the person asking",
  "Never unlocks, opens, or disarms without a person confirming",
];

const PROVIDER_CONNECT = [
  "Hearth has no screen for adding an AI provider right now. A provider the owner added earlier keeps working.",
  "Open Ask Hearth in the iPhone or iPad app. Simple commands are answered on the device, and anything more goes to the provider.",
];

function provider(slug: string, name: string, logo: CatalogLogo, summary: string, site?: string): CatalogIntegration {
  return { slug, name, group: "Assistant", logo, summary, site, platforms: APPLE, shot: ASK, does: PROVIDER_DOES, connect: PROVIDER_CONNECT };
}

export const CATALOG: CatalogIntegration[] = [
  {
    slug: "home-assistant", name: "Home Assistant", group: "Smart home", logo: HOME_ASSISTANT, platforms: BOTH, shot: THERMOSTAT,
    site: "https://www.home-assistant.io", guide: PAIR,
    summary: "The devices, rooms, and history in the Home Assistant you already run.",
    does: [
      "Lights, switches, fans, climate, locks, covers, vacuums, alarm panels, and sensors on one grid",
      "Changes made anywhere, including at the switch on the wall, show up live",
      "Your Home Assistant areas become rooms",
      "Activity merges its logbook with Hearth's, with who made each change",
    ],
    connect: [
      "In Home Assistant, open your profile, then Security, then Create token.",
      "In Hearth, open Settings, then Connections, then Add, and choose Home Assistant.",
      "Enter a name, its address (such as http://homeassistant.local:8123), and the long-lived access token, then Connect.",
    ],
  },
  {
    slug: "matter", name: "Matter", group: "Smart home", logo: { kind: "letters" }, platforms: BOTH, shot: THERMOSTAT,
    site: "https://csa-iot.org/all-solutions/matter/",
    summary: "Matter devices straight from a Matter Server, without going through Home Assistant.",
    does: [
      "Lights with colour and dimming, plugs, fans, thermostats, locks, and blinds",
      "Door, leak, motion, temperature, humidity, and battery readings",
      "Pair a new device with its code, on the web",
      "Live changes as soon as a device reports them",
    ],
    connect: [
      "Run a Matter Server. The Home Assistant Matter add-on runs one; open port 5580 in its configuration.",
      "In Hearth, open Settings, then Connections, then Add, and choose Matter server.",
      "Enter its address, such as ws://homeassistant.local:5580/ws.",
      "To add a device, choose Pair device on the Matter row and paste its pairing code. Connect Matter or Home Assistant, not both, or devices show twice.",
    ],
  },
  {
    slug: "apple-home", name: "Apple Home", group: "Smart home", logo: APPLE_LOGO, platforms: APPLE, shot: THERMOSTAT,
    site: "https://www.apple.com/home-app/",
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
    summary: "A shared shopping or to-do list from Home Assistant, on a tile anyone can add to.",
    does: [
      "Shows the items on any Home Assistant to-do list",
      "Add, check off, and remove items, as far as the list allows",
      "Clear everything that is done in one go in the app",
    ],
    connect: [
      CONNECT_HOME_ASSISTANT,
      "On the dashboard, choose Add tile, then Shopping list, and pick the list.",
    ],
  },
  {
    slug: "announcements", name: "Announcements", group: "Smart home", logo: { kind: "letters" }, platforms: BOTH,
    summary: "Type a message and the speakers in your home say it out loud.",
    does: [
      "Say anything up to 300 characters",
      "Quick phrases such as Dinner is ready and Time to go",
      "Pick one speaker or several",
    ],
    connect: [
      CONNECT_HOME_ASSISTANT,
      "Set up a text-to-speech service in Home Assistant.",
      "On the dashboard, choose Add tile, then Announce.",
    ],
  },
  {
    slug: "frigate", name: "Frigate", group: "Cameras", logo: { kind: "icon", slug: "frigate", hex: "000000" }, platforms: BOTH,
    site: "https://frigate.video",
    summary: "Live cameras and what they detected, from a Frigate NVR.",
    does: [
      "Every camera Frigate knows about, live through its go2rtc",
      "Snapshots of each camera",
      "A list of detections you can narrow to people, cars, animals, or packages, each with its clip or snapshot",
    ],
    connect: [
      "In Hearth, open Settings, then Connections, then Add, and choose Frigate.",
      "Enter its address, such as http://frigate.local:5000. Port 5000 needs no sign in.",
      "On the authenticated port, usually 8971, add a username and password or a token, then Connect.",
    ],
  },
  {
    slug: "rtsp-cameras", name: "RTSP cameras", group: "Cameras", logo: { kind: "letters" }, platforms: BOTH,
    summary: "Any camera with an RTSP stream, played through Home Assistant or your own go2rtc relay.",
    does: [
      "Add a camera by its RTSP address",
      "With Home Assistant connected, Hearth adds it there as a Generic Camera and streams it through Home Assistant",
      "Without it, the stream goes through a go2rtc relay you run",
      "Camera passwords are stored encrypted",
    ],
    connect: [
      "In Hearth, open Settings, then Cameras, then Add.",
      "Enter a name and the RTSP address, with the username and password in their own fields.",
      "Choose whether to stream it through Home Assistant or a go2rtc relay, then Add camera.",
      "Put it on the dashboard with Add tile, then Camera.",
    ],
  },
  {
    slug: "home-assistant-cameras", name: "Home Assistant cameras", group: "Cameras", logo: HOME_ASSISTANT, platforms: BOTH,
    summary: "Every camera in Home Assistant, live on a tile.",
    does: [
      "Low latency live view, falling back to slower streams or stills when needed",
      "Two-way audio on cameras that support it",
      "Snapshot mode that refreshes stills and plays live when tapped",
      "A full screen view with the controls nearby",
    ],
    connect: [
      CONNECT_HOME_ASSISTANT,
      "On the dashboard, choose Add tile, then Camera, and pick the camera.",
    ],
  },
  {
    slug: "apple-home-cameras", name: "Apple Home cameras", group: "Cameras", logo: APPLE_LOGO, platforms: APPLE,
    site: "https://www.apple.com/home-app/",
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
    slug: "doorbells", name: "Doorbells", group: "Cameras", logo: { kind: "letters" }, platforms: BOTH,
    summary: "A ring takes over the screen with the camera at the door.",
    does: [
      "Works with Home Assistant doorbell events, Matter doorbell buttons, and Apple Home doorbells in the app",
      "A ring wakes a resting wall tablet and plays the doorbell's camera, with Listen and Talk",
      "Keeps a picture of each ring for 30 days, alongside the ring in Activity",
      "Doorbell alerts on this device, and a Live Activity on iPhone",
    ],
    connect: [
      "Connect the doorbell's source: Home Assistant, a Matter Server, or Apple Home in the app.",
      "On the dashboard, choose Add tile, then Doorbell.",
      "Choose the camera at the door in the tile's Customize.",
    ],
  },
  {
    slug: "spotify", name: "Spotify", group: "Music", logo: { kind: "icon", slug: "spotify", hex: "1ED760" }, platforms: BOTH, shot: PLAYER,
    site: "https://www.spotify.com",
    summary: "Your Spotify library in the music player, on any Spotify Connect speaker.",
    does: [
      "Playlists, albums, and recent plays in the player's library",
      "Search, and see and add to the queue",
      "Play on Spotify Connect speakers and move playback between them",
      "Playing needs Spotify Premium",
    ],
    connect: [
      "In Hearth, open Settings, then Spotify. In the app it is under Connections.",
      "Create an app in the Spotify developer dashboard, tick Web API, and add the Redirect URI Hearth shows.",
      "Paste the app's Client ID into Hearth. No client secret is needed.",
      "Choose Connect Spotify and agree when Spotify asks.",
    ],
  },
  {
    slug: "jellyfin", name: "Jellyfin", group: "Music", logo: { kind: "icon", slug: "jellyfin", hex: "00A4DC" }, platforms: BOTH, shot: PLAYER,
    site: "https://jellyfin.org",
    summary: "The music on your own Jellyfin server, played on the speakers in your home.",
    does: [
      "Browse albums, artists, and playlists",
      "Search your library",
      "Play on any speaker that can play from an address, with shuffle",
    ],
    connect: [
      "In Jellyfin, open the Dashboard, then API Keys, and add one for Hearth. Or use your username and password.",
      "In Hearth, open Settings, then Connections, then Add, and choose Jellyfin.",
      "Enter its address, such as http://jellyfin.local:8096, and the key or your sign in, then Connect.",
    ],
  },
  {
    slug: "music-assistant", name: "Music Assistant", group: "Music", logo: { kind: "letters" }, platforms: BOTH, shot: PLAYER,
    site: "https://www.music-assistant.io",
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
    slug: "speaker-groups", name: "Speaker groups", group: "Music", logo: { kind: "letters" }, platforms: BOTH, shot: PLAYER,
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
    site: "https://www.apple.com/apple-intelligence/",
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
    slug: "on-device-voice", name: "On-device voice", group: "Assistant", logo: APPLE_LOGO, platforms: APPLE, shot: ASK,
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
  provider("claude", "Claude", { kind: "icon", slug: "claude", hex: "D97757" }, "Anthropic's Claude models, with your own API key, behind Ask Hearth.", "https://www.anthropic.com/api"),
  provider("chatgpt", "ChatGPT", { kind: "letters" }, "OpenAI's models, with your own API key, behind Ask Hearth.", "https://platform.openai.com"),
  provider("grok", "Grok", { kind: "letters" }, "xAI's Grok models, with your own API key, behind Ask Hearth.", "https://x.ai/api"),
  provider("gemini", "Gemini", { kind: "icon", slug: "googlegemini", hex: "8E75B2" }, "Google's Gemini models, with a key from Google AI Studio, behind Ask Hearth.", "https://aistudio.google.com"),
  provider("groq", "Groq", { kind: "letters" }, "Open models on Groq's fast inference, with your own API key, behind Ask Hearth.", "https://console.groq.com"),
  provider("meta", "Meta", { kind: "icon", slug: "meta", hex: "0467DF" }, "Meta's Muse models, with a key from the Meta developer console, behind Ask Hearth.", "https://developers.meta.com"),
  provider("your-own-server", "Your own server", { kind: "letters" }, "Any OpenAI compatible server, such as Ollama, LM Studio, vLLM, or OpenRouter, behind Ask Hearth."),
  {
    slug: "calendars", name: "Calendars", group: "Everyday", logo: { kind: "letters" }, platforms: BOTH,
    summary: "Google, Apple, and Outlook calendars on a tile, through their secret iCal address.",
    does: [
      "Shows upcoming events on a calendar tile",
      "A colour for each calendar",
      "Read only; calendar addresses are stored encrypted",
    ],
    connect: [
      "In Google Calendar on a computer, open Settings, choose the calendar, then Integrate calendar, and copy the Secret address in iCal format. Apple and Outlook webcal:// links work too.",
      "In Hearth, open Settings, then Calendars, then Add a calendar.",
      "Enter a name, paste the address, pick a colour, then Add calendar.",
    ],
  },
  {
    slug: "weather", name: "Weather", group: "Everyday", logo: { kind: "letters" }, platforms: BOTH,
    site: "https://open-meteo.com",
    summary: "Now and the days ahead for any city, from Open-Meteo.",
    does: [
      "Current conditions on a tile",
      "The next hours and this week",
      "Celsius or Fahrenheit",
      "No account or key needed",
    ],
    connect: [
      "On the dashboard, choose Add tile, then Weather.",
      "Search for a city and pick your units.",
    ],
  },
  {
    slug: "immich", name: "Immich", group: "Everyday", logo: { kind: "icon", slug: "immich", hex: "4250AF" }, platforms: BOTH,
    site: "https://immich.app",
    summary: "An album from your Immich server as the wall tablet's resting screen.",
    does: [
      "Photos from one album, with videos skipped",
      "Choose how long each photo stays",
      "Show the clock over the photos, and keep them on at night",
    ],
    connect: [
      "In Immich, open Account settings, then API keys, and make one with album.read and asset.view.",
      "In Hearth on the web, open Settings, then Wall tablet. Set Rest on to Photos and Photos from to Immich album.",
      "Enter the Immich address, the API key, and the album's address, then Connect album.",
    ],
  },
  {
    slug: "transit", name: "Transit", group: "Everyday", logo: { kind: "letters" }, platforms: BOTH,
    site: "https://www.transit.land",
    summary: "The next buses and trains from stops near home, from Transitland.",
    does: [
      "Up to four stops on a Departures tile",
      "Live times, delays, cancellations, and route colours",
      "Find stops by name or near home",
      "Try it with sample times before adding a key",
    ],
    connect: [
      "Sign up at transit.land and copy the API key from your account.",
      "In Hearth on the web, choose Add tile, then Departures, then Choose your stops.",
      "Paste the key, then find your stops.",
    ],
  },
];

export function findIntegration(slug: string) {
  return CATALOG.find(item => item.slug === slug);
}

export function worksOn({ platforms }: CatalogIntegration) {
  return platforms.includes("web") ? "the web, iPhone, and iPad" : "iPhone and iPad";
}
