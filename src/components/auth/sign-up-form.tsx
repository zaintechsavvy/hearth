"use client";

import { useRouter } from "next/navigation";
import { useState, type FormEvent } from "react";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { Input } from "@/components/arc/input/input";
import { PasswordStrength, createPasswordRules } from "@/components/arc/password-strength/password-strength";
import { MIN_PASSWORD_LENGTH } from "@/lib/auth-policy";
import { authClient } from "@/lib/auth-client";
import { nameFromEmail } from "@/lib/welcome";
import { AuthCard } from "./auth-card";
import styles from "./auth-card.module.css";

const MIN_LEVEL = 2;
const rules = createPasswordRules({ minLength: MIN_PASSWORD_LENGTH });

export function SignUpForm({ next = null, invite = null, closed = false }: { next?: string | null; invite?: string | null; closed?: boolean }) {
  const router = useRouter();
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [level, setLevel] = useState(0);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    setPending(true);
    setError(null);
    const email = String(form.get("email")).trim();
    const { error } = await authClient.signUp.email({ name: nameFromEmail(email), email, password: String(form.get("password")), ...(invite ? { invite } : {}) });
    if (error) {
      setError(error.message ?? "We could not create your account. Try again.");
      setPending(false);
      return;
    }
    router.replace(next ?? "/welcome");
    router.refresh();
  }

  if (closed) {
    return (
      <AuthCard next={next} title="Ask for an invite" description="This Hearth already has an owner. Ask them for an invite link from Settings, Household, then open it here." footer={{ prompt: "Already have an account?", href: "/sign-in", label: "Sign in" }}>
        {null}
      </AuthCard>
    );
  }

  return (
    <AuthCard
      next={next}
      title={invite ? "Join the household" : "Make yourself at home"}
      description={invite ? "Create an account to accept your invite." : "Create an account to start connecting your devices."}
      footer={{ prompt: "Already have an account?", href: "/sign-in", label: "Sign in" }}
    >
      <form className={styles.form} onSubmit={submit}>
        <Input label="Email" name="email" type="email" autoComplete="email" required autoFocus />
        <PasswordStrength label="Password" name="password" autoComplete="new-password" required rules={rules} shortLength={MIN_PASSWORD_LENGTH} onValueChange={(_, strength) => setLevel(strength.level)} />
        <Alert tone="danger" title="Could not create your account" open={Boolean(error)}>{error ?? ""}</Alert>
        <Button type="submit" size="lg" loading={pending} disabled={level < MIN_LEVEL} className={styles.submit}>Create account</Button>
      </form>
    </AuthCard>
  );
}
