"use client";

import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { Select } from "@/components/arc/select/select";
import { Glass } from "@/components/glass/glass";
import { BackgroundPicker } from "@/components/shell/background-picker";
import { useHtmlPreference } from "@/components/shell/use-html-preference";
import { useThemePreference } from "@/components/shell/use-theme-preference";
import { X } from "lucide-react";
import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { Button } from "@/components/arc/button/button";
import { Input } from "@/components/arc/input/input";
import { useStoredJson } from "@/components/shell/use-stored-json";
import { Switch } from "@/components/arc/switch/switch";
import { HAPTICS_KEY } from "@/lib/haptics";
import { play, unlock } from "cuelume";
import { SOUNDS_KEY } from "@/lib/sound";
import { Slider } from "@/components/arc/slider/slider";
import { NO_PAGE_RULES, PAGE_SCHEDULE_KEY, type PageRule } from "@/lib/page-schedule";
import { setShareBackground } from "@/lib/background-sync";
import { ACCENTS, ACCENT_KEY, DEFAULT_ACCENT, GLASS_KEY, TILE_OPACITY_KEY, type Accent, type GlassLevel, type ThemePreference } from "@/lib/theme";
import styles from "./connections.module.css";
import { MoreOptions } from "./more-options";
import { SettingsSection } from "./settings-section";
import { uuid } from "@/lib/uuid";

const capitalize = (value: string) => value[0].toUpperCase() + value.slice(1);

export function AppearanceSection({ pages, owner, shareBackground }: { pages: { id: string; name: string }[]; owner: boolean; shareBackground: boolean }) {
  const router = useRouter();
  const [accent, setAccent] = useHtmlPreference<Accent>(ACCENT_KEY, "accent", DEFAULT_ACCENT);
  const [theme, setTheme] = useThemePreference();
  const [glass, setGlass] = useHtmlPreference<GlassLevel>(GLASS_KEY, "glass", "frosted");
  const [haptics, setHaptics] = useStoredJson<boolean>(HAPTICS_KEY, true);
  const [sounds, setSounds] = useStoredJson<boolean>(SOUNDS_KEY, true);
  const [opacity, setOpacity] = useStoredJson<number | null>(TILE_OPACITY_KEY, null);
  const presetOpacity = glass === "solid" ? 1 : glass === "clear" ? .3 : .55;
  useEffect(() => {
    const root = document.documentElement;
    if (opacity) root.style.setProperty("--tile-opacity", String(opacity));
    else root.style.removeProperty("--tile-opacity");
  }, [opacity]);

  return (
    <SettingsSection id="appearance" title="Appearance" description={<>Theme, background, and sounds on this screen.</>}>
      <Glass shape="panel" className={styles.group}>
        <div className={styles.row}>
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Theme</span>
            <span className={styles.rowMeta}>System follows your device.</span>
          </div>
          <div className={styles.rowActions}>
            <SegmentedControl label="Theme" value={theme} onValueChange={value => setTheme(value as ThemePreference)} options={[{ value: "light", label: "Light" }, { value: "dark", label: "Dark" }, { value: "system", label: "System" }]} />
          </div>
        </div>
        <div className={`${styles.row} ${styles.stacked}`}>
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Background</span>
            <span className={styles.rowMeta}>Moving ones hold still when reduced motion is on.</span>
          </div>
          <BackgroundPicker showTheme={false} />
          {owner && (
            <Switch label="Share my background with the household" checked={shareBackground}
              onCheckedChange={async share => { await setShareBackground(share); router.refresh(); }} />
          )}
        </div>
        <div className={styles.row}>
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Accent</span>
            <span className={styles.rowMeta}>Switches, sliders, and selected controls.</span>
          </div>
          <div className={styles.rowActions}>
            <Select label="Accent" value={accent} onValueChange={value => setAccent(value as Accent)} options={ACCENTS.map(value => ({ value, label: capitalize(value) }))} />
          </div>
        </div>
        <div className={styles.row}>
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Sounds</span>
            <span className={styles.rowMeta}>Soft sounds for taps, scenes, timers, and the doorbell.</span>
          </div>
          <div className={styles.rowActions}>
            <Switch aria-label="Sounds" checked={sounds} onCheckedChange={on => { setSounds(on); if (on) { void unlock(); play("select", { volume: 0.45 }); } }} />
          </div>
        </div>
        <div className={styles.row}>
          <div className={styles.rowText}>
            <span className={styles.rowTitle}>Vibrate on taps</span>
            <span className={styles.rowMeta}>On phones and tablets that can.</span>
          </div>
          <div className={styles.rowActions}>
            <Switch aria-label="Vibrate on taps" checked={haptics} onCheckedChange={setHaptics} />
          </div>
        </div>
        <MoreOptions>
          <div className={`${styles.row} ${styles.stacked}`}>
            <div className={styles.rowText}>
              <span className={styles.rowTitle}>Tiles</span>
              <span className={styles.rowMeta}>Clear lets more of the background through; solid is easiest to read.</span>
            </div>
            <SegmentedControl label="Tiles" value={glass} onValueChange={value => { setGlass(value as GlassLevel); setOpacity(null); }} options={[{ value: "frosted", label: "Frosted" }, { value: "clear", label: "Clear" }, { value: "solid", label: "Solid" }]} />
            <Slider label="Tile opacity" value={Math.round((opacity ?? presetOpacity) * 100)} min={10} max={100} step={5} format={value => `${value}%`}
              onValueChange={value => setOpacity(value / 100)} />
            <span className={styles.rowMeta}>How much of the background shows through tiles that are off. Picking a style resets it.</span>
          </div>
          <PageTimes pages={pages} />
        </MoreOptions>
      </Glass>
    </SettingsSection>
  );
}

/** Pages this screen shows by time of day. A window starts its page and hands back to the first page when it ends. */
function PageTimes({ pages }: { pages: { id: string; name: string }[] }) {
  const [rules, setRules] = useStoredJson<PageRule[]>(PAGE_SCHEDULE_KEY, NO_PAGE_RULES);
  const update = (id: string, patch: Partial<PageRule>) => setRules(rules.map(rule => rule.id === id ? { ...rule, ...patch } : rule));
  const options = pages.map(page => ({ value: page.id, label: page.name }));
  return (
    <div className={`${styles.row} ${styles.stacked}`}>
      <div className={styles.rowText}>
        <span className={styles.rowTitle}>Pages by time of day</span>
        <span className={styles.rowMeta}>{pages.length > 1 ? "This screen switches to a page while its time lasts, then back to the first page." : "Add a second dashboard page, such as Night, to switch pages by time."}</span>
      </div>
      {pages.length > 1 && (
        <>
          {rules.map(rule => (
            <div key={rule.id} className={styles.pageTime}>
              <Select label="Page" value={rule.pageId} onValueChange={pageId => update(rule.id, { pageId })} options={options} />
              <Input label="From" type="time" value={rule.from} onChange={event => update(rule.id, { from: event.target.value || rule.from })} />
              <Input label="Until" type="time" value={rule.to} onChange={event => update(rule.id, { to: event.target.value || rule.to })} />
              <Button variant="ghost" size="sm" className={styles.pageTimeRemove} aria-label="Remove this time" onClick={() => setRules(rules.filter(item => item.id !== rule.id))}><X size={16} strokeWidth={1.75} aria-hidden="true" /></Button>
            </div>
          ))}
          <Button variant="secondary" size="sm" className={styles.alignEnd} onClick={() => setRules([...rules, { id: uuid(), pageId: pages[pages.length - 1].id, from: "22:00", to: "07:00" }])}>Add a time</Button>
        </>
      )}
    </div>
  );
}
