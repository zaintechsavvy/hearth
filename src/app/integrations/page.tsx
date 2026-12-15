import type { Metadata } from "next";
import Link from "next/link";
import { Logo } from "@/components/brand/logo";
import { getUser } from "@/lib/session";
import base from "../how-it-works/page.module.css";
import guide from "../guide/guide.module.css";
import styles from "./page.module.css";

export const metadata: Metadata = {
  title: "Integrations",
  description: "The systems and services Hearth connects to.",
};

interface Integration {
  name: string;
  appOnly?: boolean;
}

const GROUPS: { title: string; items: Integration[] }[] = [
  {
    title: "Smart home",
    items: [{ name: "Home Assistant" }, { name: "Matter" }, { name: "Apple Home", appOnly: true }, { name: "Home Assistant lists" }, { name: "Announcements" }],
  },
  {
    title: "Cameras",
    items: [{ name: "Frigate" }, { name: "RTSP cameras" }, { name: "Home Assistant cameras" }, { name: "Apple Home cameras", appOnly: true }, { name: "Doorbells" }],
  },
  {
    title: "Music",
    items: [{ name: "Spotify" }, { name: "Jellyfin" }, { name: "Music Assistant" }, { name: "Speaker groups" }, { name: "Google Cast speakers" }],
  },
  {
    title: "Assistant",
    items: [
      { name: "Apple Intelligence", appOnly: true }, { name: "On-device voice", appOnly: true }, { name: "Claude" }, { name: "ChatGPT" }, { name: "Grok" },
      { name: "Gemini" }, { name: "Groq" }, { name: "Meta" }, { name: "Your own server" },
    ],
  },
  {
    title: "Everyday",
    items: [{ name: "Calendars" }, { name: "Weather" }, { name: "Immich" }, { name: "Transit" }],
  },
];

/** The systems and services Hearth connects to, as a plain grouped list. */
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
            <p className={base.lede}>Hearth sits on top of what you already run. Everything here works on the web and in the iPhone and iPad app unless noted.</p>
          </div>
          <div className={styles.groups}>
            {GROUPS.map(group => (
              <section key={group.title} className={styles.group} aria-label={group.title}>
                <h2 className={styles.heading}>{group.title}</h2>
                <ul className={styles.list}>
                  {group.items.map(({ name, appOnly }) => (
                    <li key={name} className={styles.item}>
                      {name}
                      {appOnly && <span className={styles.note}>iPhone & iPad</span>}
                    </li>
                  ))}
                </ul>
              </section>
            ))}
          </div>
          <div className={base.copy}>
            <p className={base.body}>
              Plus Siri and Shortcuts, Control Center, Live Activities, Focus filters and Picture in Picture on iPhone and iPad, and alerts by web push or Apple notifications. Runs on Docker, the Home Assistant add-on, or Vercel.
            </p>
            <p className={base.body}>
              <Link href="/install" className={guide.open}>Install Hearth</Link> to connect any of these.
            </p>
          </div>
        </main>
      </div>
    </>
  );
}
