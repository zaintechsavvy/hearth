import type { Metadata } from "next";
import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import {
  Activity, AudioLines, Bell, BellRing, Bot, CalendarDays, Cast, Cctv, Cloud, CloudSun, Container, Database, Disc3, HousePlug, House, Images, Library, ListChecks,
  Megaphone, Mic, Moon, Music, Network, PictureInPicture2, Puzzle, ScanEye, Server, Sparkles, Speaker, Timer, ToggleRight, TramFront, Video,
} from "lucide-react";
import { Logo } from "@/components/brand/logo";
import { getUser } from "@/lib/session";
import base from "../how-it-works/page.module.css";
import guide from "../guide/guide.module.css";
import styles from "./page.module.css";

export const metadata: Metadata = {
  title: "Integrations",
  description: "Everything Hearth connects to, and whether it works on the web, in the iPhone and iPad app, or both.",
};

type Where = "Web" | "iPhone & iPad" | "Server";
const BOTH: Where[] = ["Web", "iPhone & iPad"];
const APP: Where[] = ["iPhone & iPad"];
const WEB: Where[] = ["Web"];
const SERVER: Where[] = ["Server"];

interface Integration {
  name: string;
  body: string;
  icon: LucideIcon;
  where: Where[];
}

const GROUPS: { id: string; title: string; body: string; items: Integration[] }[] = [
  {
    id: "smart-home", title: "Smart home",
    body: "Hearth sits on top of the systems you already run. Commands from every screen go through the server, so the household PIN and guest rules always apply.",
    items: [
      { name: "Home Assistant", body: "Lights, climate, locks, covers, sensors, scenes and history, over its API with a long-lived token.", icon: House, where: BOTH },
      { name: "Matter", body: "Devices on a Matter Server, controlled directly without going through Home Assistant.", icon: Network, where: BOTH },
      { name: "Apple Home", body: "HomeKit accessories controlled on the device through your home hub. The server never sees them.", icon: HousePlug, where: APP },
      { name: "Home Assistant lists", body: "To-do lists from Home Assistant on a tile, to tick off from the wall.", icon: ListChecks, where: BOTH },
      { name: "Announcements", body: "Type a message and chosen speakers say it out loud, through Home Assistant text to speech.", icon: Megaphone, where: BOTH },
    ],
  },
  {
    id: "cameras", title: "Cameras",
    body: "Live video relayed by the server, with stills when a stream will not play, and a doorbell that takes over the screen.",
    items: [
      { name: "Frigate", body: "Cameras from a Frigate NVR, with what each one detected.", icon: ScanEye, where: BOTH },
      { name: "RTSP cameras", body: "Any RTSP camera through the bundled go2rtc relay, so screens never see camera passwords.", icon: Cctv, where: BOTH },
      { name: "Home Assistant cameras", body: "Every camera Home Assistant knows, streamed live through Hearth.", icon: Video, where: BOTH },
      { name: "Apple Home cameras", body: "Cameras and doorbells in your Apple Homes, streamed by your home hub straight to the device.", icon: Cctv, where: APP },
      { name: "Doorbells", body: "A ring fills the screen with that door's camera and keeps a picture in Activity.", icon: BellRing, where: BOTH },
    ],
  },
  {
    id: "music", title: "Music",
    body: "One player for every library, on any speaker in the house.",
    items: [
      { name: "Spotify", body: "Search, playlists, albums and recent plays, on any Spotify Connect speaker.", icon: Music, where: BOTH },
      { name: "Jellyfin", body: "Your own music library, played on any speaker that takes an address to play.", icon: Library, where: BOTH },
      { name: "Music Assistant", body: "The library and players of Music Assistant, through Home Assistant.", icon: Disc3, where: BOTH },
      { name: "Speaker groups", body: "Group speakers, such as Sonos, through Home Assistant, with one volume that keeps their balance.", icon: Speaker, where: BOTH },
      { name: "Google Cast speakers", body: "An idle Cast speaker is woken for Spotify through Spotcast in Home Assistant.", icon: Cast, where: BOTH },
    ],
  },
  {
    id: "assistant", title: "Ask Hearth",
    body: "Ask in words, or by voice in the app. An AI provider is optional and uses your own API key; it never unlocks or opens a door on its own.",
    items: [
      { name: "Apple Intelligence", body: "Answers worked out on the device with Apple's on-device model, where available.", icon: Sparkles, where: APP },
      { name: "On-device voice", body: "Speech turned into text on the device. Audio is never recorded or sent.", icon: Mic, where: APP },
      { name: "Claude", body: "Anthropic's models, with an API key from the Anthropic console.", icon: Bot, where: BOTH },
      { name: "ChatGPT", body: "OpenAI's models, with an API key from the OpenAI platform.", icon: Bot, where: BOTH },
      { name: "Grok", body: "xAI's models, with an API key from the xAI console.", icon: Bot, where: BOTH },
      { name: "Gemini", body: "Google's models, with an API key from Google AI Studio.", icon: Bot, where: BOTH },
      { name: "Groq", body: "Open models hosted by Groq, with an API key from the Groq console.", icon: Bot, where: BOTH },
      { name: "Meta", body: "Meta's Muse models, with a key from the Meta developer console.", icon: Bot, where: BOTH },
      { name: "Your own server", body: "Any OpenAI-compatible server, such as Ollama, with or without a key.", icon: Server, where: BOTH },
    ],
  },
  {
    id: "everyday", title: "Everyday",
    body: "The things a household checks on the way out the door.",
    items: [
      { name: "Calendars", body: "Any iCal or webcal feed, from Google, Apple, Outlook and others, on an agenda tile.", icon: CalendarDays, where: BOTH },
      { name: "Weather", body: "Forecasts and city search from Open-Meteo, with no key to set up.", icon: CloudSun, where: BOTH },
      { name: "Immich", body: "An Immich album as the photo frame a resting wall tablet shows.", icon: Images, where: BOTH },
      { name: "Transit", body: "Live departures from nearby stops through Transitland, or your own Transitland server.", icon: TramFront, where: BOTH },
    ],
  },
  {
    id: "apple", title: "Apple platform",
    body: "What only a native app can do, with no setup.",
    items: [
      { name: "Siri and Shortcuts", body: "Run a scene, lock up, close the garage, set the thermostat or dim a room by voice or in a shortcut.", icon: AudioLines, where: APP },
      { name: "Control Center", body: "Controls for a device, a door or garage, and a scene, working while the app is closed.", icon: ToggleRight, where: APP },
      { name: "Live Activities", body: "An open garage, a running timer or the doorbell on the Lock Screen and in the Dynamic Island.", icon: Activity, where: APP },
      { name: "Focus filters", body: "Show a chosen dashboard page while a Focus is on, such as the bedroom page in Sleep.", icon: Moon, where: APP },
      { name: "Picture in Picture", body: "Keep a camera playing over other apps.", icon: PictureInPicture2, where: APP },
    ],
  },
  {
    id: "alerts", title: "Alerts",
    body: "Doorbell rings, leaks, smoke, jammed locks and doors left open, delivered to each screen that asked.",
    items: [
      { name: "Web push", body: "Alerts in any browser that supports push, even with Hearth closed.", icon: Bell, where: WEB },
      { name: "Apple Push Notifications", body: "Alerts while the app is closed, with the camera's snapshot, once the server has APNs set up.", icon: BellRing, where: APP },
    ],
  },
  {
    id: "hosting", title: "Hosting",
    body: "Hearth is a server you run yourself. See the install guide for each.",
    items: [
      { name: "Docker", body: "Compose runs Hearth beside Postgres and the go2rtc camera relay, on amd64 or arm64.", icon: Container, where: SERVER },
      { name: "Home Assistant add-on", body: "Runs inside Home Assistant OS, with its database in Home Assistant backups.", icon: Puzzle, where: SERVER },
      { name: "Vercel", body: "A hosted dashboard with a Neon database, for Home Assistant reachable from the internet.", icon: Cloud, where: SERVER },
      { name: "Postgres", body: "Bundled by default, or any Postgres, such as Neon, Supabase or your own server.", icon: Database, where: SERVER },
      { name: "Upstash QStash", body: "Switches devices when their timers end, on a hosted server with nothing running between requests.", icon: Timer, where: SERVER },
    ],
  },
];

/** Everything Hearth connects to, grouped, with where each one works. */
export default async function IntegrationsPage() {
  const signedIn = Boolean(await getUser());
  return (
    <>
      <div className={base.backdrop} aria-hidden="true">
        <span className={base.edgeTop} />
        <span className={base.edgeBottom} />
      </div>
      <div className={base.page}>
        <header className={`${base.header} ${base.card}`}>
          <Link href="/" aria-label="Hearth home"><Logo /></Link>
          <Link href={signedIn ? "/dashboard" : "/sign-in"} className={base.signIn}>{signedIn ? "Open Hearth" : "Sign in"}</Link>
        </header>
        <main className={base.main}>
          <div className={base.intro}>
            <h1 className={base.title}>Integrations</h1>
            <p className={base.lede}>Everything Hearth connects to, and whether it works on the web, in the iPhone and iPad app, or both.</p>
            <nav className={guide.jump} aria-label="Kinds of integration">
              {GROUPS.map(group => <a key={group.id} href={`#${group.id}`} className={guide.jumpLink}><span className={guide.number}>{group.items.length}</span>{group.title}</a>)}
            </nav>
          </div>
          {GROUPS.map(group => (
            <section key={group.id} id={group.id} className={styles.group} aria-labelledby={`${group.id}-title`}>
              <div className={base.copy}>
                <h2 id={`${group.id}-title`} className={base.heading}>{group.title}</h2>
                <p className={base.body}>{group.body}</p>
              </div>
              <ul className={styles.grid}>
                {group.items.map(({ name, body, icon: Icon, where }) => (
                  <li key={name} className={`${base.card} ${styles.item}`}>
                    <div className={styles.top}>
                      <span className={styles.icon} aria-hidden="true"><Icon size={18} strokeWidth={1.75} /></span>
                      <h3 className={styles.name}>{name}</h3>
                    </div>
                    <p className={base.body}>{body}</p>
                    <p className={styles.where} aria-label={`Works on ${where.join(" and ")}`}>
                      {where.map(place => <span key={place} className={styles.tag}>{place}</span>)}
                    </p>
                  </li>
                ))}
              </ul>
            </section>
          ))}
          <p className={base.body}>
            <Link href="/install" className={guide.open}>Install Hearth</Link> to connect any of these, or see <Link href="/how-it-works" className={guide.open}>how it fits together</Link>.
          </p>
        </main>
      </div>
    </>
  );
}
