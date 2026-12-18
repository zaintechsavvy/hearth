import type { Metadata } from "next";
import Link from "next/link";
import { Logo } from "@/components/brand/logo";
import { siteOnly } from "@/lib/light-mode";
import { getUser } from "@/lib/session";
import base from "../how-it-works/page.module.css";
import guide from "../guide/guide.module.css";

export const metadata: Metadata = {
  title: "Install Hearth",
  description: "Run Hearth with Docker, as a Home Assistant add-on, or on Vercel.",
};

const REPOSITORY = "https://github.com/zaintechsavvy/hearth";
const RAW = "https://raw.githubusercontent.com/zaintechsavvy/hearth/main";
const GUIDE = `${REPOSITORY}/blob/main/docs/install.md`;
const VERCEL = "https://vercel.com/new/clone?repository-url=https%3A%2F%2Fgithub.com%2Fzaintechsavvy%2Fhearth&project-name=hearth&repository-name=hearth&env=BETTER_AUTH_SECRET,BETTER_AUTH_URL&envDescription=BETTER_AUTH_SECRET%20is%20a%20long%20random%20value%20%28openssl%20rand%20-base64%2032%29%20that%20you%20keep%20forever.%20BETTER_AUTH_URL%20is%20the%20address%20you%20will%20open%20Hearth%20at%2C%20such%20as%20https%3A%2F%2F%3Cproject%3E.vercel.app%3B%20you%20can%20correct%20it%20after%20the%20first%20deploy.&envLink=https%3A%2F%2Fgithub.com%2Fzaintechsavvy%2Fhearth%2Fblob%2Fmain%2Fdocs%2Fvercel.md&stores=%5B%7B%22type%22%3A%22integration%22%2C%22integrationSlug%22%3A%22neon%22%2C%22productSlug%22%3A%22neon%22%2C%22protocol%22%3A%22storage%22%7D%5D";

const STEPS = [
  {
    id: "docker", title: "Docker",
    body: "For a mini PC, a NAS, or a Raspberry Pi 4 or 5 that stays on. Every feature works, and Compose runs Hearth beside its own Postgres server and the go2rtc camera relay.",
    points: ["A 64-bit machine: amd64 or arm64.", "About 1 GB of free memory and 1 GB of disk.", "Open port 3000 on that machine and create your account."],
    code: [
      "mkdir hearth && cd hearth",
      `curl -fsSLO ${RAW}/compose.yml`,
      `curl -fsSL -o .env ${RAW}/.env.example`,
      `mkdir go2rtc && curl -fsSL -o go2rtc/go2rtc.yaml ${RAW}/go2rtc/go2rtc.yaml`,
      "sed -i.bak \"s|^BETTER_AUTH_SECRET=.*|BETTER_AUTH_SECRET=$(openssl rand -base64 32)|; s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(openssl rand -hex 16)|\" .env",
      "docker compose pull && docker compose up -d",
    ],
  },
  {
    id: "home-assistant", title: "Home Assistant add-on",
    body: "For Home Assistant OS, with nothing else to run. Hearth keeps its database and secret inside the add-on, and Home Assistant backups include both.",
    points: ["Open Settings, then Apps (Add-ons before 2026.2), the store, and Repositories.", "Add the repository below, install Hearth, and start it.", "Hearth opens on port 3000 rather than in the sidebar, because it must be served from the root of its address."],
    code: [REPOSITORY],
  },
  {
    id: "vercel", title: "Vercel",
    body: "For trying Hearth, or a hosted dashboard with no machine at home. Home Assistant must be reachable from the internet, and automations and sensor history need a server that stays on.",
    points: ["Deploy creates the project with a Neon database.", "It asks for BETTER_AUTH_SECRET, made with the command below, and BETTER_AUTH_URL, the address you will open Hearth at.", "Each deploy updates the database before it builds."],
    code: ["openssl rand -base64 32", "https://<project>.vercel.app"],
    link: { href: VERCEL, label: "Deploy to Vercel" },
  },
  {
    id: "address", title: "Your Hearth's address",
    body: "The iPhone and iPad app asks for the address you open Hearth at in a browser. It is the same address as BETTER_AUTH_URL, and if it opens Hearth's sign in page in Safari, it will work in the app.",
    points: ["Docker: the machine's address and port 3000, or the HTTPS domain you put in front of it.", "Home Assistant add-on: your Home Assistant address on port 3000.", "Vercel: your project's vercel.app address, or your own domain."],
    code: ["http://192.168.1.20:3000", "http://homeassistant.local:3000", "https://<project>.vercel.app"],
  },
  {
    id: "after", title: "After installing",
    body: "Connect Home Assistant with a long-lived access token from your profile, under Security. Give Hearth an HTTPS address so phones can install it and get alerts, and keep BETTER_AUTH_SECRET safe: without it, stored tokens and passwords cannot be read.",
    points: ["Add every address you open Hearth at to TRUSTED_ORIGINS.", "Set DISABLE_SIGNUP=true once your household has its accounts.", "Upgrade with the command below; pin a version in compose.yml to choose when."],
    code: ["docker compose pull && docker compose up -d"],
  },
];

/** A public summary of docs/install.md, laid out like the setup guide, linking to the full guide for every setting. */
export default async function InstallPage() {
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
            <h1 className={base.title}>Install Hearth</h1>
            <p className={base.lede}>Run it at home with Docker, inside Home Assistant, or hosted on Vercel, then open it in any browser or the iPhone and iPad app.</p>
            <nav className={guide.jump} aria-label="Ways to install">
              {STEPS.map((step, index) => <a key={step.id} href={`#${step.id}`} className={guide.jumpLink}><span className={guide.number}>{index + 1}</span>{step.title}</a>)}
            </nav>
          </div>
          {STEPS.map((step, index) => (
            <section key={step.id} id={step.id} className={`${base.section} ${guide.step}`} aria-labelledby={`${step.id}-title`}>
              <div className={guide.copy}>
                <span className={guide.number} aria-hidden="true">{index + 1}</span>
                <h2 id={`${step.id}-title`} className={base.heading}>{step.title}</h2>
                <p className={base.body}>{step.body}</p>
                <ul className={guide.points}>{step.points.map(point => <li key={point}>{point}</li>)}</ul>
                {step.link && <a href={step.link.href} className={guide.button} target="_blank" rel="noreferrer">{step.link.label}</a>}
              </div>
              <div className={`${base.card} ${guide.figure}`}>
                <pre className={guide.code}>{step.code.join("\n")}</pre>
              </div>
            </section>
          ))}
          <p className={base.body}>
            <a href={GUIDE} className={guide.open} target="_blank" rel="noreferrer">Read the full install guide</a> for every setting, backups, and HTTPS with Caddy, nginx, Traefik or Tailscale.
          </p>
        </main>
      </div>
    </>
  );
}
