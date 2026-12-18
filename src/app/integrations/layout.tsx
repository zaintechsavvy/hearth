import Link from "next/link";
import { DocsSidebar } from "@/components/docs/docs-sidebar";
import { Logo } from "@/components/brand/logo";
import styles from "@/components/docs/docs.module.css";
import { siteOnly } from "@/lib/light-mode";

export default function IntegrationsLayout({ children }: LayoutProps<"/integrations">) {
  return (
    <>
      <header className={styles.header}>
        <div className={styles.bar}>
          <Link href="/" className={styles.brand} aria-label="Hearth home"><Logo /></Link>
          <span className={styles.section}>Docs</span>
          <nav className={styles.topLinks} aria-label="Site">
            <Link href="/install">Install</Link>
            <a href="https://github.com/zaintechsavvy/hearth" target="_blank" rel="noreferrer">GitHub</a>
            {!siteOnly() && <Link href="/dashboard" className={styles.open}>Open Hearth</Link>}
          </nav>
        </div>
      </header>
      <div className={styles.shell}>
        <DocsSidebar />
        <div className={styles.content}>{children}</div>
      </div>
    </>
  );
}
