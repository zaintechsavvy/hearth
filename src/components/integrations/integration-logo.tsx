import type { CSSProperties } from "react";
import type { CatalogIntegration } from "@/lib/integrations-catalog";
import styles from "./integration-logo.module.css";

/** WCAG relative luminance of a six digit hex colour. */
function luminance(hex: string) {
  const [r, g, b] = [0, 2, 4].map(i => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= .03928 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4;
  });
  return .2126 * r + .7152 * g + .0722 * b;
}

/** A Simple Icons mark in its brand colour on a neutral tile, or a lettermark for brands Simple Icons does not carry. */
export function IntegrationLogo({ integration, size }: { integration: CatalogIntegration; size: number }) {
  const { logo, name } = integration;
  const tone = logo.kind === "icon" ? luminance(logo.hex) : 1;
  return (
    <span className={styles.tile} style={{ "--size": `${size}px` } as CSSProperties} aria-hidden="true">
      {logo.kind === "icon"
        ? <span className={`${styles.mark} ${tone < .03 ? styles.ink : tone < .2 ? styles.deep : ""}`} style={{ "--brand": `#${logo.hex}`, "--icon": `url(/integrations/${logo.slug}.svg)` } as CSSProperties} />
        : <span className={styles.letters}>{logo.letters ?? name.slice(0, 1)}</span>}
    </span>
  );
}
