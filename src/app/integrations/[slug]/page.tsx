import type { Metadata } from "next";
import type { CSSProperties } from "react";
import Image from "next/image";
import Link from "next/link";
import { notFound } from "next/navigation";
import { IntegrationLogo } from "@/components/integrations/integration-logo";
import docs from "@/components/docs/docs.module.css";
import { CATALOG, findIntegration, type Shot, worksOn } from "@/lib/integrations-catalog";
import styles from "./page.module.css";

export const dynamicParams = false;

const SOURCE = "https://github.com/zaintechsavvy/hearth/blob/main/src/lib/integrations-catalog.ts";

function Picture({ shot }: { shot: Shot }) {
  return (
    <figure className={styles.figure}>
      <Image
        unoptimized
        src={shot.src}
        width={shot.width}
        height={shot.height}
        alt={shot.alt}
        className={shot.src.startsWith("/landing/") ? styles.phone : shot.framed ? styles.device : styles.screen}
        style={{ "--natural": `${shot.width / 2}px` } as CSSProperties}
      />
      <figcaption className={docs.fine}>{shot.alt}</figcaption>
    </figure>
  );
}

export function generateStaticParams() {
  return CATALOG.map(({ slug }) => ({ slug }));
}

export async function generateMetadata({ params }: PageProps<"/integrations/[slug]">): Promise<Metadata> {
  const integration = findIntegration((await params).slug);
  return integration ? { title: `${integration.name} integration`, description: integration.summary } : {};
}

export default async function IntegrationPage({ params }: PageProps<"/integrations/[slug]">) {
  const integration = findIntegration((await params).slug);
  if (!integration) notFound();
  const { name, group, summary, does, connect, resources, shot } = integration;
  const index = CATALOG.indexOf(integration);
  const [previous, next] = [CATALOG[index - 1], CATALOG[index + 1]];
  const outline = [
    { id: "features", label: "Features" },
    { id: "setup", label: "Setup" },
    ...(shot ? [{ id: "preview", label: "Preview" }] : []),
    { id: "resources", label: "Resources" },
  ];
  return (
    <div className={styles.layout}>
      <article className={styles.article}>
        <header className={styles.intro}>
          <ol className={docs.crumbs}>
            <li><Link href="/integrations">Integrations</Link></li>
            <li><Link href={`/integrations#${group}`}>{group}</Link></li>
            <li aria-current="page">{name}</li>
          </ol>
          <div className={styles.titleRow}>
            <IntegrationLogo integration={integration} size={44} />
            <h1 className={docs.title}>{name}</h1>
          </div>
          <p className={docs.lede}>{summary}</p>
          <dl className={styles.facts}>
            <div><dt>Category</dt><dd>{group}</dd></div>
            <div><dt>Works on</dt><dd>{worksOn(integration)}</dd></div>
          </dl>
        </header>
        <section id="features" className={styles.section}>
          <h2 className={styles.heading}>Features</h2>
          <ul className={styles.points}>{does.map(point => <li key={point}>{point}</li>)}</ul>
        </section>
        <section id="setup" className={styles.section}>
          <h2 className={styles.heading}>Setup</h2>
          <ol className={styles.steps}>
            {connect.map(step => typeof step === "string"
              ? <li key={step}>{step}</li>
              : <li key={step.text}>{step.text}<Picture shot={step.shot} /></li>)}
          </ol>
        </section>
        {shot && (
          <section id="preview" className={styles.section}>
            <h2 className={styles.heading}>Preview</h2>
            <Picture shot={shot} />
          </section>
        )}
        <section id="resources" className={styles.section}>
          <h2 className={styles.heading}>Resources</h2>
          <ul className={styles.resources}>
            {resources.map(({ label, href }) => (
              <li key={href}>
                {href.startsWith("/")
                  ? <Link href={href} className={styles.resource}>{label}</Link>
                  : <a href={href} className={styles.resource} target="_blank" rel="noreferrer">{label}<span>{new URL(href).hostname.replace(/^www\./, "")}</span></a>}
              </li>
            ))}
          </ul>
        </section>
        <nav className={styles.pager} aria-label="More integrations">
          {previous ? <Link href={`/integrations/${previous.slug}`} className={styles.pagerLink}><span>Previous</span>{previous.name}</Link> : <span />}
          {next && <Link href={`/integrations/${next.slug}`} className={`${styles.pagerLink} ${styles.pagerNext}`}><span>Next</span>{next.name}</Link>}
        </nav>
        <p className={docs.fine}>Product names and logos are trademarks of their respective owners; Hearth is not affiliated with them.</p>
      </article>
      <aside className={styles.toc} aria-label="On this page">
        <p className={styles.tocHeading}>On this page</p>
        <ul>{outline.map(({ id, label }) => <li key={id}><a href={`#${id}`}>{label}</a></li>)}</ul>
        <a href={SOURCE} className={styles.edit} target="_blank" rel="noreferrer">Edit this page on GitHub</a>
      </aside>
    </div>
  );
}
