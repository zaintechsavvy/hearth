import Link from "next/link";
import { ArrowRight } from "lucide-react";
import { glassClass } from "@/components/glass/glass";
import { siteOnly } from "@/lib/light-mode";
import styles from "./demo-pill.module.css";

/** Says the home is a demo, with the way to a real one. */
export function DemoPill() {
  return (
    <p className={`${glassClass("pill")} ${styles.pill}`}>
      <span className={styles.note}>You&apos;re exploring a demo home.</span>
      <span className={styles.short}>Demo home</span>
      <Link href={siteOnly() ? "/install" : "/sign-up"} className={styles.link}>Make it yours<ArrowRight size={14} strokeWidth={2} aria-hidden="true" /></Link>
    </p>
  );
}
