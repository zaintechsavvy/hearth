"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useState } from "react";
import { IntegrationLogo } from "@/components/integrations/integration-logo";
import { CATALOG, GROUPS } from "@/lib/integrations-catalog";
import styles from "./docs.module.css";

const START = [
  { href: "/install", label: "Install" },
  { href: "/guide", label: "Pairing guide" },
  { href: "/how-it-works", label: "How it works" },
  { href: "/integrations", label: "Integrations overview" },
];

/** Every docs page grouped like the catalog; on narrow screens it folds behind a button that closes again on navigation. */
export function DocsSidebar() {
  const path = usePathname();
  const [openOn, setOpenOn] = useState<string | null>(null);
  const open = openOn === path;
  const current = CATALOG.find(item => path === `/integrations/${item.slug}`);
  const link = (href: string) => `${styles.navLink} ${path === href ? styles.active : ""}`;
  return (
    <nav className={styles.sidebar} aria-label="Documentation">
      <button type="button" className={styles.drawerSummary} aria-expanded={open} onClick={() => setOpenOn(open ? null : path)}>
        {current?.name ?? "Integrations"}
      </button>
      <div className={`${styles.navGroups} ${open ? styles.navOpen : ""}`}>
          <div className={styles.navGroup}>
            <p className={styles.navHeading}>Getting started</p>
            <ul>
              {START.map(({ href, label }) => (
                <li key={href}><Link href={href} className={link(href)} aria-current={path === href ? "page" : undefined}>{label}</Link></li>
              ))}
            </ul>
          </div>
          {GROUPS.map(group => (
            <div key={group} className={styles.navGroup}>
              <p className={styles.navHeading}>{group}</p>
              <ul>
                {CATALOG.filter(item => item.group === group).map(item => {
                  const href = `/integrations/${item.slug}`;
                  return (
                    <li key={item.slug}>
                      <Link href={href} className={link(href)} aria-current={path === href ? "page" : undefined}>
                        <IntegrationLogo integration={item} size={18} />
                        {item.name}
                      </Link>
                    </li>
                  );
                })}
              </ul>
            </div>
          ))}
      </div>
    </nav>
  );
}
