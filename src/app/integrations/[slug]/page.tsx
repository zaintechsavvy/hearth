import type { Metadata } from "next";
import Image from "next/image";
import Link from "next/link";
import { notFound } from "next/navigation";
import { Logo } from "@/components/brand/logo";
import { IntegrationLogo } from "@/components/integrations/integration-logo";
import { CATALOG, findIntegration, worksOn } from "@/lib/integrations-catalog";
import base from "../../how-it-works/page.module.css";
import guide from "../../guide/guide.module.css";
import list from "../page.module.css";
import styles from "./page.module.css";

export const dynamicParams = false;

export function generateStaticParams() {
  return CATALOG.map(({ slug }) => ({ slug }));
}

export async function generateMetadata({ params }: PageProps<"/integrations/[slug]">): Promise<Metadata> {
  const integration = findIntegration((await params).slug);
  return integration ? { title: `${integration.name} integration`, description: integration.summary } : {};
}

/** One integration: what it does in Hearth and how to connect it, on the same plain backdrop as the list. */
export default async function IntegrationPage({ params }: PageProps<"/integrations/[slug]">) {
  const integration = findIntegration((await params).slug);
  if (!integration) notFound();
  const { name, summary, does, connect, site, guide: steps, shot } = integration;
  return (
    <>
      <div className={base.backdrop} aria-hidden="true">
        <span className={base.edgeTop} />
        <span className={base.edgeBottom} />
      </div>
      <div className={base.page}>
        <header className={`${base.header} ${base.card}`}>
          <Link href="/" aria-label="Hearth home"><Logo /></Link>
          <Link href="/dashboard" className={base.signIn}>Open Hearth</Link>
        </header>
        <main className={base.main}>
          <div className={styles.layout}>
            <div className={styles.content}>
              <Link href="/integrations" className={styles.back}>All integrations</Link>
              <div className={styles.intro}>
                <IntegrationLogo integration={integration} size={56} />
                <h1 className={base.title}>{name}</h1>
                <p className={base.lede}>{summary}</p>
                <p className={styles.meta}>Works on {worksOn(integration)}</p>
              </div>
              <section className={styles.section} aria-labelledby="does">
                <h2 id="does" className={base.heading}>What you can do</h2>
                <ul className={styles.points}>
                  {does.map(point => <li key={point} className={base.body}>{point}</li>)}
                </ul>
              </section>
              <section className={styles.section} aria-labelledby="connect">
                <h2 id="connect" className={base.heading}>How to connect</h2>
                <ol className={styles.steps}>
                  {connect.map(step => <li key={step} className={base.body}>{step}</li>)}
                </ol>
                {(site || steps) && (
                  <p className={styles.links}>
                    {steps && <Link href={steps.href} className={guide.open}>{steps.label}</Link>}
                    {site && <a href={site} className={guide.open} target="_blank" rel="noreferrer">{name} website</a>}
                  </p>
                )}
              </section>
            </div>
            {shot && <Image unoptimized src={shot.src} width={723} height={1502} alt={shot.alt} className={styles.shot} />}
          </div>
          <p className={list.trademarks}>Product names and logos are trademarks of their respective owners; Hearth is not affiliated with them.</p>
        </main>
      </div>
    </>
  );
}
