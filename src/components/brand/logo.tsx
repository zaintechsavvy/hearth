import { useId } from "react";
import { MARK } from "@/lib/brand";
import styles from "./logo.module.css";

/** The house mark in its gradient: slate where `--foreground` is dark, pale where it is light (see `--mark-*` in globals.css). */
export function LogoMark({ size = 24 }: { size?: number }) {
  const id = useId();
  return (
    <svg className={styles.mark} width={size} height={size} viewBox={MARK.bounds} aria-hidden="true">
      <defs>
        <linearGradient id={id} x1="0" y1="122" x2="0" y2="907" gradientUnits="userSpaceOnUse">
          <stop offset="0" className={styles.top} />
          <stop offset=".5" className={styles.mid} />
          <stop offset="1" className={styles.bottom} />
        </linearGradient>
      </defs>
      <path d={MARK.path} fill={`url(#${id})`} fillRule="evenodd" />
    </svg>
  );
}

/** The mark beside the Noto Serif wordmark, in the same gradient. */
export function Logo() {
  return (
    <span className={styles.logo}>
      <LogoMark />
      <span className={styles.word}>Hearth</span>
    </span>
  );
}
