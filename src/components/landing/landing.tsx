"use client";

import Image from "next/image";
import Link from "next/link";
import { motion, useReducedMotion, type HTMLMotionProps } from "motion/react";
import { Button } from "@/components/arc/button/button";
import { motionTokens } from "@/components/arc/lib/motion-tokens";
import { Logo } from "@/components/brand/logo";
import { useRouter } from "next/navigation";
import { ConnectsDiagram } from "@/app/how-it-works/diagrams";
import styles from "./landing.module.css";

const GITHUB = "https://github.com/zaintechsavvy/hearth";

type Shot = { src: string; alt: string; width: number; height: number };

/** The app's captures, framed as the device they were taken on: dark, with Frosted tiles at 15%, in either site theme. */
const IPAD = { width: 2315, height: 1765 };
const IPHONE = { width: 723, height: 1502 };
const WALL = { width: 1447, height: 1103 };

/** A feature shows framed captures of the app on a tablet or a phone. */
const FEATURES: { title: string; body: string; points: string[]; device: "tablet" | "phone"; shots: Shot[] }[] = [
  {
    title: "A grid you arrange yourself",
    body: "Start empty and add what you reach for. Drag tiles into any cell, gaps and all, and pick a size from 1×1 to 4×3. No YAML.",
    points: ["Lights, locks, garage doors, cameras, climate, scenes", "Each screen width keeps its own layout", "Swipe between pages and rooms on a tablet"],
    device: "tablet",
    shots: [{ src: "/landing/ipad-home.webp", ...IPAD, alt: "Hearth on an iPad: rooms to pick from, the front door lock, the living room thermostat and the garage door, lights and fans, scenes and recent activity" }],
  },
  {
    title: "Customize any tile",
    body: "Every tile opens its own settings, so a lamp, a lock and a scene can each look and act the way you want.",
    points: ["Size, icon and colour", "What a press and a hold do"],
    device: "phone",
    shots: [{ src: "/landing/iphone-customize.webp", ...IPHONE, alt: "Customize for the kitchen pendants on an iPhone: the tile as it will look, the device it shows, its template and its icon" }],
  },
  {
    title: "Climate you can feel",
    body: "The thermostat glows warm from the top when you raise it and cool from the bottom when you lower it, and stays softly lit while the system runs.",
    points: ["Heat, cool and auto with one tap", "History chart one press away", "Celsius or Fahrenheit"],
    device: "phone",
    shots: [{ src: "/landing/iphone-thermostat.webp", ...IPHONE, alt: "The living room thermostat full screen on an iPhone, heating to 22 degrees" }],
  },
  {
    title: "What happened, and who did it",
    body: "Activity lists every change from Hearth and Home Assistant alike, even while no screen was open. Noisy devices fold into one line you can open.",
    points: ["Credits the person, scene or automation, and says where", "Doorbell rings come with a picture", "Mute a device that talks too much, Apple Home ones too"],
    device: "phone",
    shots: [{ src: "/landing/iphone-activity.webp", ...IPHONE, alt: "Activity on an iPhone, grouping the day's changes and who made them" }],
  },
  {
    title: "Music in every room",
    body: "Play from Spotify, Jellyfin or Music Assistant on any speaker in the house, from the wall or your phone.",
    points: ["Group speakers to play the same thing everywhere", "Browse your library and queue what plays next"],
    device: "phone",
    shots: [{ src: "/landing/iphone-player.webp", ...IPHONE, alt: "The music player on an iPhone, playing The Kid LAROI on the living room speaker" }],
  },
  {
    title: "Ask Hearth",
    body: "Type or speak what you want and Ask Hearth does it on your devices. In the iPhone and iPad app it is a conversation on Apple's on-device model.",
    points: ["Follows along: turn it off, then back on", "Plays, pauses and skips the music", "Never unlocks or opens a door on its own"],
    device: "phone",
    shots: [{ src: "/landing/iphone-ask.webp", ...IPHONE, alt: "Ask Hearth on an iPhone, turning the ceiling fan on, off and back on" }],
  },
  {
    title: "Fits in your pocket too",
    body: "The same home on your phone, with the same tiles, in the browser or the iPhone app.",
    points: ["Pages and rooms you can swipe", "Ask by typing or speaking", "Guests can be invited with a code"],
    device: "phone",
    shots: [{ src: "/landing/iphone-home.webp", ...IPHONE, alt: "Hearth on an iPhone showing rooms and tiles" }],
  },
];

const NATIVE_SHOTS: { name: string; alt: string; caption: string; tablet?: boolean }[] = [
  { name: "iphone-thermostat", alt: "The living room thermostat full screen on an iPhone, heating to 22 degrees", caption: "Thermostat" },
  { name: "iphone-ask", alt: "Ask Hearth on an iPhone, turning the ceiling fan on, off and back on", caption: "Ask Hearth" },
  { name: "iphone-player", alt: "The music player on an iPhone, playing The Kid LAROI on the living room speaker", caption: "Music" },
  { name: "ipad-wall", alt: "An iPad on the wall resting on the digital clock, with the date and the weather", caption: "Wall clock", tablet: true },
];

/** A silent screen recording laid over its framed screenshot's screen, which shows until the first frame loads and stays alone for reduced motion. */
function Loop({ name, className }: { name: string; className: string }) {
  return (
    <video className={className} autoPlay muted loop playsInline aria-hidden="true">
      <source src={`/landing/${name}.mp4`} type="video/mp4" />
    </video>
  );
}

const FAQS: [string, string][] = [
  ["Why not the default Home Assistant dashboard, Mushroom, or Bubble Card?", "Those are great if you enjoy building cards in YAML. Hearth is for a screen the whole household uses: you arrange it by dragging, it rests as a clock, the doorbell takes over the screen, and nothing needs editing in a text file."],
  ["Does it replace Home Assistant?", "No. Hearth sits on top of the Home Assistant you already run and talks to it over its API. Your automations, devices and history stay where they are."],
  ["Does it need the cloud?", "No. It runs on your own server or a small machine at home. Nothing is sent anywhere except to your Home Assistant."],
  ["What tablets work?", "Any recent browser, or the native app on an iPad or iPhone. A tablet on the wall is the main target; turn on wall mode in Settings and set the tablet to never lock."],
  ["Is it free?", "Yes. Hearth is open source under the MIT license."],
];

export function Landing({ signIn }: { signIn: boolean }) {
  const router = useRouter();
  const reduce = useReducedMotion();
  const rise = (delay = 0): HTMLMotionProps<"div"> => reduce ? {} : {
    initial: { opacity: 0, y: 14 },
    whileInView: { opacity: 1, y: 0 },
    viewport: { once: true, margin: "-80px" },
    transition: { duration: motionTokens.duration.considered * 1.4, delay, ease: [...motionTokens.ease.enter] },
  };

  return (
    <div className={styles.page}>
      <header className={styles.header} data-on-wall>
        <Logo />
        <nav className={styles.headerNav} aria-label="Site">
          <Link href="/how-it-works" className={styles.textLink}>How it works</Link>
          <Link href="/install" className={styles.textLink}>Install</Link>
          <Link href="/integrations" className={styles.textLink}>Integrations</Link>
          <a href={GITHUB} className={styles.textLink} target="_blank" rel="noreferrer">GitHub</a>
          {signIn && <Link href="/sign-in" className={styles.textLink}>Sign in</Link>}
        </nav>
      </header>

      <main>
        <section className={styles.hero}>
          <motion.div className={styles.copy} data-on-wall {...rise()}>
            <h1 className={styles.title}>Home controls, <em className={styles.highlight}>beautifully calm.</em></h1>
            <p className={styles.lede}>
              A self-hosted Home Assistant dashboard, made for a tablet on the wall, with a native app for iPhone and iPad.
            </p>
            <div className={styles.actions}>
              <Button size="lg" onClick={() => router.push("/demo")}>Try the demo home</Button>
              <a href={GITHUB} className={styles.ghost} target="_blank" rel="noreferrer">View on GitHub</a>
            </div>
            <p className={styles.meta}>Free and open source · MIT · Runs on your own server</p>
          </motion.div>

          <motion.div className={styles.tablet} {...rise(0.1)}>
            <Image unoptimized src="/landing/ipad-wall-home.webp" {...IPAD} alt="The Hearth app on an iPad in wall tablet mode: the clock, the front door lock, the living room thermostat and the garage door, lights and fans, scenes and recent activity" className={styles.tabletShot} loading="eager" fetchPriority="high" />
            <div className={styles.phone}>
              <Image unoptimized src="/landing/iphone-home.webp" {...IPHONE} alt="The Hearth app on an iPhone: the same lock, garage door and thermostat tiles, with the music that is playing" className={styles.phoneShot} loading="eager" />
              {!reduce && <Loop name="iphone-thermostat-turn" className={styles.phoneLoop} />}
            </div>
          </motion.div>
        </section>

        <section className={styles.rest}>
          <motion.div className={styles.restCopy} {...rise()}>
            <h2 className={styles.heading}>When nobody is looking</h2>
            <p className={styles.body}>
              After a few quiet minutes the wall tablet rests on a clock you can read across the room: an analog face in the colour you pick, a luxury dial with Roman numerals, or large digits. It can dim at night, and wakes when someone walks by or rings the bell.
            </p>
            <ul className={styles.points}>
              <li>Analog, luxury, or digital, in the colour and brightness you pick</li>
              <li>Optional night dim, and a red clock after dark</li>
              <li>A photo frame from your own pictures or Immich</li>
              <li>Wakes on motion, a door opening, or the doorbell</li>
            </ul>
          </motion.div>
          <motion.div className={styles.restShots} {...rise(0.1)}>
            <Image unoptimized src="/landing/ipad-analog.webp" {...WALL} alt="An iPad on the wall resting on an analog face: large overlapping numerals behind white hands" className={styles.restShot} />
            <Image unoptimized src="/landing/ipad-luxury.webp" {...WALL} alt="An iPad on the wall resting on the luxury dial: Roman numerals and sword hands on a deep green face" className={`${styles.restShot} ${styles.restShotBack}`} />
          </motion.div>
        </section>

        <section className={styles.features} aria-label="Features">
          {FEATURES.map((f, i) => (
            <motion.article key={f.title} className={`${styles.feature} ${i % 2 ? styles.flip : ""}`} {...(rise() as HTMLMotionProps<"article">)}>
              <div className={styles.featureCopy}>
                <h2 className={styles.heading}>{f.title}</h2>
                <p className={styles.body}>{f.body}</p>
                <ul className={styles.points}>{f.points.map(p => <li key={p}>{p}</li>)}</ul>
              </div>
              <div className={`${styles.featureDevices} ${f.device === "phone" ? styles.featurePhones : ""}`}>
                {f.shots.map(shot => <Image key={shot.alt} unoptimized src={shot.src} width={shot.width} height={shot.height} alt={shot.alt} className={styles.deviceShot} sizes="(min-width: 900px) 760px, 92vw" />)}
              </div>
            </motion.article>
          ))}
        </section>

        <section className={styles.native}>
          <motion.div className={styles.nativeCopy} {...rise()}>
            <h2 className={styles.heading}>Also on iPhone and iPad</h2>
            <p className={styles.body}>A native app signs in to your own Hearth server with the same account and the same tiles, and an iPad on the wall rests on the clock.</p>
            <Link href="/install" className={styles.ghost}>Read the install guide</Link>
          </motion.div>
          <motion.div className={styles.nativeShots} {...rise(0.08)}>
            {NATIVE_SHOTS.map(s => (
              <figure key={s.name} className={s.tablet ? styles.nativeTablet : styles.nativePhone}>
                <Image unoptimized src={`/landing/${s.name}.webp`} {...(s.tablet ? WALL : IPHONE)} alt={s.alt} className={styles.nativeShot} />
                <figcaption className={styles.nativeCaption}>{s.caption}</figcaption>
              </figure>
            ))}
          </motion.div>
        </section>

        <section className={styles.how}>
          <motion.div className={styles.howCopy} {...rise()}>
            <h2 className={styles.heading}>How it works</h2>
            <p className={styles.body}>Your screens only talk to Hearth. Hearth talks to Home Assistant, Matter and your cameras, keeps its own database, and pushes every change to each screen the moment it happens.</p>
            <Link href="/how-it-works" className={styles.ghost}>See how it fits together</Link>
          </motion.div>
          <motion.div className={styles.howShot} {...rise(0.08)}>
            <ConnectsDiagram />
          </motion.div>
        </section>

        <section className={styles.host}>
          <motion.div {...rise()}>
            <h2 className={styles.heading}>Runs on your own server</h2>
            <p className={styles.body}>Docker Compose brings up Hearth, a Postgres database and the go2rtc camera relay. Point it at your Home Assistant and open it on any screen in the house.</p>
          </motion.div>
          <motion.pre className={styles.code} {...(rise(0.08) as HTMLMotionProps<"pre">)}>
{`git clone ${GITHUB}
cd hearth
cp .env.example .env
echo "BETTER_AUTH_SECRET=$(openssl rand -base64 32)" >> .env
docker compose up -d`}
          </motion.pre>
          <p className={styles.meta}>Prefer a hosted database? Hearth also runs on Vercel with Neon or Supabase. See the README.</p>
        </section>

        <section className={styles.faq}>
          <h2 className={styles.heading}>Questions</h2>
          <dl className={styles.faqList}>
            {FAQS.map(([q, a]) => (
              <div key={q} className={styles.faqItem}>
                <dt className={styles.faqQ}>{q}</dt>
                <dd className={styles.body}>{a}</dd>
              </div>
            ))}
          </dl>
        </section>

        <section className={styles.final} data-on-wall>
          <h2 className={styles.finalTitle}>Make the wall the calmest screen in the house.</h2>
          <div className={styles.actions}>
            <Button size="lg" onClick={() => router.push("/demo")}>Try the demo home</Button>
            <a href={GITHUB} className={styles.ghost} target="_blank" rel="noreferrer">View on GitHub</a>
          </div>
        </section>
      </main>

      <footer className={styles.footer}>
        <Logo />
        <span>MIT license · <a href={GITHUB} className={styles.textLink} target="_blank" rel="noreferrer">Source on GitHub</a> · <Link href="/integrations" className={styles.textLink}>Integrations</Link> · <Link href="/privacy" className={styles.textLink}>Privacy</Link> · <a href="/support" className={styles.textLink}>Support</a></span>
      </footer>
    </div>
  );
}
