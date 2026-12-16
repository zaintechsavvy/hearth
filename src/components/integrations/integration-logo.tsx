import { BellRing, CalendarDays, Cctv, CloudSun, type LucideIcon, Megaphone, Mic, Speaker, TrainFront } from "lucide-react";
import Image from "next/image";
import type { CSSProperties } from "react";
import type { CatalogIntegration, Glyph } from "@/lib/integrations-catalog";
import styles from "./integration-logo.module.css";

const GLYPHS: Record<Glyph, LucideIcon> = {
  camera: Cctv,
  doorbell: BellRing,
  announce: Megaphone,
  speakers: Speaker,
  calendar: CalendarDays,
  weather: CloudSun,
  transit: TrainFront,
  voice: Mic,
};

/** WCAG relative luminance of a six digit hex colour. */
function luminance(hex: string) {
  const [r, g, b] = [0, 2, 4].map(i => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= .03928 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4;
  });
  return .2126 * r + .7152 * g + .0722 * b;
}

function Mark({ integration: { logo } }: { integration: CatalogIntegration }) {
  switch (logo.kind) {
    case "icon": {
      const tone = luminance(logo.hex);
      const style = { "--brand": `#${logo.hex}`, "--icon": `url(/integrations/${logo.file ?? `${logo.slug}.svg`})` } as CSSProperties;
      return <span className={`${styles.mark} ${tone < .03 ? styles.ink : tone < .2 ? styles.deep : ""}`} style={style} />;
    }
    case "image":
      return <Image unoptimized src={logo.src} width={128} height={128} alt="" className={styles.image} />;
    case "glyph": {
      const Icon = GLYPHS[logo.glyph];
      return <Icon className={styles.glyph} strokeWidth={1.75} />;
    }
  }
}

/** A brand mark on a neutral tile, or an icon for entries that are not a brand. */
export function IntegrationLogo({ integration, size }: { integration: CatalogIntegration; size: number }) {
  return (
    <span className={styles.tile} style={{ "--size": `${size}px` } as CSSProperties} aria-hidden="true">
      <Mark integration={integration} />
    </span>
  );
}
