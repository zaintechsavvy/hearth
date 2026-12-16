import { Button } from "@/components/arc/button/button";
import styles from "./welcome.module.css";

export interface StepNav {
  onBack?: () => void;
  onSkip: () => void;
  onNext: () => void;
}

interface StepActionsProps extends Omit<StepNav, "onNext"> {
  /** The main button; a step that is a form submits it. Null leaves it out, for a step whose choices are the action. */
  label?: string | null;
  onContinue?: () => void;
  pending?: boolean;
  disabled?: boolean;
  /** Steps that offer nothing to skip once done hide Skip. */
  skippable?: boolean;
}

/** Back on the left; Skip and the main button on the right. */
export function StepActions({ onBack, onSkip, label = "Continue", onContinue, pending = false, disabled = false, skippable = true }: StepActionsProps) {
  return (
    <div className={styles.actions}>
      {onBack && <Button type="button" variant="ghost" onClick={onBack} disabled={pending}>Back</Button>}
      <span className={styles.spacer} />
      {skippable && <Button type="button" variant="ghost" onClick={onSkip} disabled={pending}>Skip</Button>}
      {label !== null && <Button type={onContinue ? "button" : "submit"} onClick={onContinue} loading={pending} disabled={disabled}>{label}</Button>}
    </div>
  );
}

export function StepHeading({ title, description }: { title: string; description: string }) {
  return (
    <div className={styles.heading}>
      <h1 className={styles.title}>{title}</h1>
      <p className={styles.description}>{description}</p>
    </div>
  );
}
