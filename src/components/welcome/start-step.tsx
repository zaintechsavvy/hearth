"use client";

import { useEffect, useEffectEvent, useState } from "react";
import { Alert } from "@/components/arc/alert/alert";
import { Skeleton } from "@/components/arc/skeleton/skeleton";
import { TemplateGrid, useTemplateChoices, type TemplateChoice } from "@/components/dashboard/template-picker";
import { useHome } from "@/components/dashboard/use-home";
import { saveLayout } from "@/lib/actions";
import { HOME_PAGE_ID } from "@/lib/dashboard/layout";
import { StepActions, StepHeading, type StepNav } from "./step-actions";
import styles from "./welcome.module.css";

const NOTHING = { devices: [], cameras: [], scenes: [] };

/** A starting layout filled with the devices just connected; a home with none goes straight on. */
export function StartStep({ onBack, onSkip, onFinish }: Omit<StepNav, "onNext"> & { onFinish: () => Promise<void> }) {
  const { home } = useHome();
  const choices = useTemplateChoices(home ?? NOTHING);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const empty = home !== undefined && home.devices.length === 0 && home.cameras.length === 0;

  const finishEmpty = useEffectEvent(() => void onFinish());
  useEffect(() => { if (empty) finishEmpty(); }, [empty]);

  const choose = async ({ tiles }: TemplateChoice) => {
    setPending(true);
    const result = await saveLayout(tiles, HOME_PAGE_ID);
    if (!result.ok) {
      setPending(false);
      return setError(result.error);
    }
    await onFinish();
  };

  return (
    <div className={styles.step}>
      <StepHeading title="Pick a starting point" description="Each one is filled with your own devices. Move, resize, or swap any tile later." />
      {home ? <TemplateGrid choices={choices} onChoose={choose} disabled={pending} /> : <Skeleton lines={4} label="Loading your devices" />}
      <Alert tone="danger" title="Could not save the layout" open={Boolean(error)}>{error ?? ""}</Alert>
      <StepActions onBack={onBack} onSkip={onSkip} label={null} pending={pending} />
    </div>
  );
}
