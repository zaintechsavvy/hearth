"use client";

import { Volume2 } from "lucide-react";
import { useState, type ReactNode } from "react";
import { Slider } from "@/components/arc/slider/slider";
import { useHome } from "@/components/dashboard/use-home";
import { groupMembers, groupVolume, groupVolumes } from "@/lib/devices/groups";
import type { MediaPlayerDevice } from "@/lib/devices/types";
import type { Send } from "./media-hooks";
import { OutputIcon } from "./output-icon";
import styles from "./media-tile.module.css";

/** A grouped player's volume: the whole group at once, keeping each speaker's balance, then each speaker on its own. */
export function GroupVolume({ device, send, disabled, onError }: { device: MediaPlayerDevice; send: Send; disabled: boolean; onError: (error: Error) => void }) {
  const { home, send: sendTo } = useHome();
  const members = groupMembers(device, home?.devices ?? []);
  const level = groupVolume(members);
  const sendFor = (member: MediaPlayerDevice): Send => member.id === device.id ? send : command => sendTo(member, command);
  const run = (work: Promise<unknown>[]) => Promise.all(work).catch(onError);
  if (members.length < 2 || level === null) return null;
  return (
    <section className={styles.groupVolume} aria-label="Volume">
      <span className={styles.groupLabel}>Volume</span>
      <Level label="Group volume" name="All speakers" icon={<Volume2 size={18} strokeWidth={1.75} aria-hidden="true" />} value={level} disabled={disabled}
        onCommit={target => {
          const changes = new Map(groupVolumes(members, target).map(change => [change.id, change.value]));
          return run(members.flatMap(member => changes.has(member.id) ? [sendFor(member)({ type: "volume", value: changes.get(member.id) ?? 0 })] : []));
        }} />
      {members.map(member => member.volume !== null && (
        <Level key={member.id} label={`${member.name} volume`} name={member.name} icon={<OutputIcon name={member.name} size={18} />} value={member.volume} disabled={disabled || !member.can.volume}
          onCommit={value => run([sendFor(member)({ type: "volume", value })])} />
      ))}
    </section>
  );
}

function Level({ label, name, icon, value, disabled, onCommit }: { label: string; name: string; icon: ReactNode; value: number; disabled: boolean; onCommit: (value: number) => Promise<unknown> }) {
  const [draft, setDraft] = useState<number | null>(null);
  return (
    <div className={styles.level}>
      <span className={styles.levelName}>{name}</span>
      <div className={styles.volume}>
        <Slider label={label} value={draft ?? value} min={0} max={100} showValue={false} disabled={disabled} format={level => `${level}%`} start={icon}
          onValueChange={setDraft}
          onValueCommit={level => {
            setDraft(level);
            void onCommit(level).finally(() => setDraft(null));
          }} />
      </div>
    </div>
  );
}
