import { ChevronDown } from "lucide-react";
import type { ReactNode } from "react";
import styles from "./connections.module.css";

/** Options most people never change, folded away until asked for: as the last rows of a panel, or `inline` inside a row. */
export function MoreOptions({ label = "Advanced", inline = false, children }: { label?: string; inline?: boolean; children: ReactNode }) {
  return (
    <details className={inline ? styles.moreInline : styles.more}>
      <summary className={styles.moreSummary}>{label}<ChevronDown size={16} strokeWidth={1.75} aria-hidden="true" /></summary>
      {inline ? <div className={styles.moreBody}>{children}</div> : children}
    </details>
  );
}
