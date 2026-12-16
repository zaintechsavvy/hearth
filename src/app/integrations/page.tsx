import type { Metadata } from "next";
import Link from "next/link";
import { IntegrationLogo } from "@/components/integrations/integration-logo";
import docs from "@/components/docs/docs.module.css";
import { CATALOG, GROUPS } from "@/lib/integrations-catalog";
import styles from "./page.module.css";

export const metadata: Metadata = {
  title: "Integrations",
  description: "The systems and services Hearth connects to.",
};

export default function IntegrationsPage() {
  return (
    <article className={styles.page}>
      <header className={styles.intro}>
        <h1 className={docs.title}>Integrations</h1>
        <p className={docs.lede}>Hearth sits on top of what you already run. Each integration works on the web and in the iPhone and iPad app unless it says otherwise.</p>
      </header>
      {GROUPS.map(group => (
        <section key={group} className={styles.group} aria-labelledby={group}>
          <h2 id={group} className={styles.heading}>{group}</h2>
          <ul className={styles.cards}>
            {CATALOG.filter(item => item.group === group).map(item => (
              <li key={item.slug}>
                <Link href={`/integrations/${item.slug}`} className={styles.card}>
                  <span className={styles.cardTop}>
                    <IntegrationLogo integration={item} size={32} />
                    {!item.platforms.includes("web") && <span className={styles.badge}>iPhone & iPad</span>}
                  </span>
                  <span className={styles.name}>{item.name}</span>
                  <span className={styles.summary}>{item.summary}</span>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      ))}
      <section className={styles.group} aria-labelledby="platform">
        <h2 id="platform" className={styles.heading}>Platform</h2>
        <p className={styles.summary}>
          Siri and Shortcuts, Control Center, Live Activities, Focus filters and Picture in Picture on iPhone and iPad, with alerts by web push or Apple notifications. Hearth runs on Docker, the Home Assistant add-on, or Vercel; see <Link href="/install">Install</Link>.
        </p>
      </section>
      <p className={docs.fine}>Product names and logos are trademarks of their respective owners; Hearth is not affiliated with them.</p>
    </article>
  );
}
