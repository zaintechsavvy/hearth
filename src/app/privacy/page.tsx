import type { Metadata } from "next";
import Link from "next/link";
import { Logo } from "@/components/brand/logo";
import { siteOnly } from "@/lib/light-mode";
import { getUser } from "@/lib/session";
import base from "../how-it-works/page.module.css";
import guide from "../guide/guide.module.css";

export const metadata: Metadata = {
  title: "Privacy policy",
  description: "What Hearth keeps, where it keeps it, and who else sees it, for the web app and the iPhone and iPad app.",
};

const ISSUES = "https://github.com/zaintechsavvy/hearth/issues";
const UPDATED = "December 14, 2026";

const SECTIONS = [
  {
    id: "who", title: "Who holds your data",
    body: "Hearth is open source software that you run yourself, with Docker, as a Home Assistant add-on, or on Vercel. Whoever runs a Hearth server holds the data in it. If you run your own, that is you, and nothing reaches the people who make Hearth. The iPhone and iPad app talks only to the server you sign in to; until you change it, the sign in screen suggests hearth-kappa-six.vercel.app, a hosted Hearth run by the project on Vercel with a Neon database.",
    points: [],
  },
  {
    id: "server", title: "What the server keeps",
    body: "A Hearth server keeps what it needs to show your home and nothing more. Each item is kept until you change or delete it, unless a shorter time is given.",
    points: [
      "Your account: your name, email address, and a hashed password. Sessions record the browser or app and the IP address they came from, so you can be signed in.",
      "Your home: dashboard layout, pages, rooms, scenes, automations, reminders, household widgets such as notes and Wi-Fi details, the weather city you pick, and the backgrounds you upload.",
      "Activity history of what happened at home and who did it, kept 60 days; sensor readings Hearth records itself, kept 30 days; and doorbell pictures from your own cameras, kept 30 days.",
      "Connections to Home Assistant, Matter, Frigate, Jellyfin, cameras, calendars, Spotify and AI providers. Their addresses, tokens, keys and passwords are encrypted with AES-256-GCM under a key only the server holds.",
      "Push subscriptions and Apple Push Notification service tokens for the browsers and devices that asked for alerts, removed when they stop working.",
    ],
  },
  {
    id: "device", title: "What stays on your device",
    body: "Some things never reach a Hearth server at all.",
    points: [
      "Apple Home: the app reads and controls your HomeKit accessories and cameras straight from your device to your home hub. Nothing from HomeKit is sent to Hearth.",
      "Voice: when you hold the microphone in Ask Hearth, what you say is turned into text on the device. Audio is never recorded, stored, or sent.",
      "On-device AI: on devices with Apple Intelligence, Ask Hearth works out its answer on the device. Elsewhere, your question goes to your Hearth server and on to the AI provider you set up.",
      "Wake on approach: a resting wall tablet can use its front camera to notice someone walking up. Frames are looked at on the device and never kept or sent.",
      "Preferences for one screen, such as theme, tile style, and wall tablet settings, are kept in the browser's local storage or on the device.",
    ],
  },
  {
    id: "third-parties", title: "Services Hearth talks to",
    body: "Hearth sends data to another service only to do what you asked, and only when you or the server's operator connects it. Home Assistant, Matter, Frigate, Jellyfin, Immich and your cameras are your own systems.",
    points: [
      "Spotify, when you connect your account: what to play and on which speaker. Spotify also serves album art to your browser.",
      "An AI provider you choose, such as Anthropic, OpenAI, Google, Groq, xAI, or your own server: your Ask Hearth question and the names and states of the devices it needs to answer.",
      "Open-Meteo for weather and city search, with the city's coordinates; Transitland for departures, when you add a key; the calendars whose addresses you add.",
      "Apple Push Notification service and your browser's push service, to deliver alerts.",
      "Upstash QStash, when the server's operator turns it on, to run timers at the right moment on a hosted server.",
      "Vercel and Neon host the project's own server and its database. A server you run yourself uses whatever you run it on.",
    ],
  },
  {
    id: "tracking", title: "No analytics, tracking, or ads",
    body: "Hearth has no analytics, advertising, crash reporting, or tracking of any kind, in the web app or the iPhone and iPad app. Nothing is sold or shared for advertising, and nothing follows you across other apps or websites.",
    points: [],
  },
  {
    id: "cookies", title: "Cookies",
    body: "Hearth sets a session cookie to keep you signed in, and a short-lived cookie while you connect Spotify. There are no advertising or third-party cookies.",
    points: [],
  },
  {
    id: "deletion", title: "Deleting your data",
    body: "Delete account, in Settings on the web or under your account in the app's Settings, deletes your account and everything the server keeps for it: your home, connections, history, uploads and devices. Removing a connection deletes its stored tokens straight away. On a server you run yourself, you can also delete the database.",
    points: [],
  },
  {
    id: "children", title: "Children",
    body: "Hearth is for running a household and is not directed at children under 13. The project's server does not knowingly hold data from children; if you think a child has made an account there, open an issue and it will be deleted.",
    points: [],
  },
  {
    id: "changes", title: "Changes",
    body: `When this policy changes, the new version is posted here with a new date, and the history of every change stays in the public repository. Last updated ${UPDATED}.`,
    points: [],
  },
];

/** The privacy policy for the web app and the iPhone and iPad app, laid out like the other public pages. */
export default async function PrivacyPage() {
  const site = siteOnly();
  const signedIn = !site && Boolean(await getUser());
  return (
    <>
      <div className={base.backdrop} aria-hidden="true">
        <span className={base.edgeTop} />
        <span className={base.edgeBottom} />
      </div>
      <div className={base.page}>
        <header className={`${base.header} ${base.card}`}>
          <Link href="/" aria-label="Hearth home"><Logo /></Link>
          {!site && <Link href={signedIn ? "/dashboard" : "/sign-in"} className={base.signIn}>{signedIn ? "Open Hearth" : "Sign in"}</Link>}
        </header>
        <main className={base.main}>
          <div className={base.intro}>
            <h1 className={base.title}>Privacy policy</h1>
            <p className={base.lede}>What Hearth keeps, where it keeps it, and who else sees it, for the web app and the iPhone and iPad app.</p>
          </div>
          {SECTIONS.map(section => (
            <section key={section.id} id={section.id} className={base.copy} aria-labelledby={`${section.id}-title`}>
              <h2 id={`${section.id}-title`} className={base.heading}>{section.title}</h2>
              <p className={base.body}>{section.body}</p>
              {section.points.length > 0 && <ul className={guide.points}>{section.points.map(point => <li key={point}>{point}</li>)}</ul>}
            </section>
          ))}
          <section id="contact" className={base.copy} aria-labelledby="contact-title">
            <h2 id="contact-title" className={base.heading}>Contact</h2>
            <p className={base.body}>
              Questions about privacy, or a request about data on the project&apos;s server: <a href={ISSUES} className={guide.open} target="_blank" rel="noreferrer">open an issue on GitHub</a>. Leave personal details out of the issue; it is public.
            </p>
          </section>
        </main>
      </div>
    </>
  );
}
