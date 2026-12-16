import type { Metadata } from "next";
import Link from "next/link";
import { Logo } from "@/components/brand/logo";
import { IntegrationLogo } from "@/components/integrations/integration-logo";
import { CATALOG, GROUPS } from "@/lib/integrations-catalog";
import { getUser } from "@/lib/session";
import base from "../how-it-works/page.module.css";
import guide from "../guide/guide.module.css";
import styles from "./page.module.css";

export const metadata: Metadata = {
  title: "Integrations",
  description: "The systems and services Hearth connects to.",
};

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
              <section key={group} className={styles.group} aria-label={group}>
                <h2 className={styles.heading}>{group}</h2>
                <ul className={styles.list}>
                  {CATALOG.filter(item => item.group === group).map(item => (
                    <li key={item.slug} className={styles.item}>
                      <Link href={`/integrations/${item.slug}`} className={styles.link}>
                        <IntegrationLogo integration={item} size={22} />
                        {item.name}
                      </Link>
                      {!item.platforms.includes("web") && <span className={styles.note}>iPhone & iPad</span>}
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
          <p className={styles.trademarks}>Product names and logos are trademarks of their respective owners; Hearth is not affiliated with them.</p>
        </main>
      </div>
    </>
  );
}
