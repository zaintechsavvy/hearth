"use client";

import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { motionTokens } from "@/components/arc/lib/motion-tokens";
import { glassClass } from "@/components/glass/glass";
import type { HomeLocation } from "@/lib/automations/types";
import type { IntegrationKind } from "@/lib/integrations/types";
import { currentStep, welcomeSteps, type WelcomeStep } from "@/lib/welcome";
import { finishWelcome } from "@/lib/welcome-actions";
import { ConnectStep } from "./connect-step";
import { HomeStep } from "./home-step";
import { NameStep } from "./name-step";
import { StartStep } from "./start-step";
import styles from "./welcome.module.css";

const LEAVE_S = 0.4;
const SLIDE_PX = 16;
const slide = (distance: number) => ({
  enter: (towards: number) => ({ opacity: 0, x: towards * distance }),
  center: { opacity: 1, x: 0 },
  exit: (towards: number) => ({ opacity: 0, x: towards * -distance }),
});

interface WelcomeFlowProps {
  name: string;
  owner: boolean;
  /** The step in the address, so a reload resumes there. */
  requested: string | null;
  location: HomeLocation | null;
  connections: { id: string; name: string; kind: IntegrationKind }[];
}

/** First-run setup, one question at a time, ending on the dashboard. */
export function WelcomeFlow({ name, owner, requested, location, connections }: WelcomeFlowProps) {
  const router = useRouter();
  const reduce = useReducedMotion();
  const [connected, setConnected] = useState(connections.length > 0);
  const steps = welcomeSteps(owner ? "owner" : "member", connected);
  const [step, setStep] = useState(() => currentStep(steps, requested));
  const [direction, setDirection] = useState(1);
  const [leaving, setLeaving] = useState(false);
  const index = steps.indexOf(step);

  const go = (next: WelcomeStep, towards: 1 | -1) => {
    setDirection(towards);
    setStep(next);
    window.history.replaceState(null, "", `/welcome?step=${next}`);
  };
  const finish = async () => {
    await finishWelcome();
    setLeaving(true);
  };
  const forward = () => index + 1 < steps.length ? go(steps[index + 1], 1) : finish();
  const back = index > 0 ? () => go(steps[index - 1], -1) : undefined;
  const nav = { onBack: back, onSkip: forward, onNext: forward };

  return (
    <motion.section
      className={`${glassClass()} ${styles.card}`}
      data-wide={step === "start" || undefined}
      aria-label="Set up Hearth"
      initial={reduce ? false : { opacity: 0, y: 12 }}
      animate={{ opacity: leaving ? 0 : 1, y: 0 }}
      transition={{ duration: leaving ? LEAVE_S : motionTokens.duration.considered, ease: [...motionTokens.ease.enter] }}
      onAnimationComplete={() => {
        if (!leaving) return;
        router.replace("/dashboard");
        router.refresh();
      }}
    >
      {steps.length > 1 && (
        <ol className={styles.dots} aria-label={`Step ${index + 1} of ${steps.length}`}>
          {steps.map((item, at) => <li key={item} className={styles.dot} data-current={at === index || undefined} data-done={at < index || undefined} />)}
        </ol>
      )}
      <AnimatePresence mode="wait" initial={false} custom={direction}>
        <motion.div
          key={step}
          className={styles.stage}
          custom={direction}
          variants={slide(reduce ? 0 : SLIDE_PX)}
          initial="enter"
          animate="center"
          exit="exit"
          transition={{ duration: motionTokens.duration.standard, ease: [...motionTokens.ease.standard] }}
        >
          {step === "name" && <NameStep initial={name} {...nav} />}
          {step === "home" && <HomeStep initial={location} {...nav} />}
          {step === "connect" && <ConnectStep connections={connections} onConnected={() => setConnected(true)} {...nav} />}
          {step === "start" && <StartStep {...nav} onFinish={finish} />}
        </motion.div>
      </AnimatePresence>
    </motion.section>
  );
}
