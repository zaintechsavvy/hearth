import type { Role } from "@/lib/household";

export const WELCOME_STEPS = ["name", "home", "connect", "start"] as const;
export type WelcomeStep = (typeof WELCOME_STEPS)[number];

/**
 * The steps someone is shown: an owner names themself, places the home, connects it, and picks a starting layout once
 * something is connected. Someone who joined another person's home only says what to call them.
 */
export function welcomeSteps(role: Role, connected: boolean): WelcomeStep[] {
  if (role !== "owner") return ["name"];
  return connected ? [...WELCOME_STEPS] : WELCOME_STEPS.filter(step => step !== "start");
}

/** The step to show: the one in the address, so a reload resumes there, or the first. */
export function currentStep(steps: WelcomeStep[], requested: string | null | undefined): WelcomeStep {
  return steps.find(step => step === requested) ?? steps[0];
}

/** An owner who never finished or skipped setup, and whose home has nothing in it, which anyone set up before /welcome existed would. */
export function needsWelcome({ role, onboardedAt, integrations, cameras, tiles }: { role: Role; onboardedAt: Date | null; integrations: number; cameras: number; tiles: number }) {
  return role === "owner" && onboardedAt === null && integrations + cameras + tiles === 0;
}

/** A first guess at a name from an email address, for sign up, which needs one before /welcome asks: sam.lee@ becomes Sam Lee. */
export function nameFromEmail(email: string) {
  const local = email.split("@")[0].split("+")[0];
  const words = local.split(/[._-]+/).filter(word => /[a-z]/i.test(word));
  return words.map(word => word[0].toUpperCase() + word.slice(1).toLowerCase()).join(" ").slice(0, 60) || "Friend";
}

export function greetingWords(hour: number) {
  return hour < 5 ? "Good evening" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening";
}

/** The city a time zone is named after, as a name for a location found by the browser: America/New_York becomes New York. */
export function cityOfTimeZone(zone: string) {
  const city = zone.includes("/") ? zone.split("/").pop() : null;
  return city ? city.replaceAll("_", " ") : null;
}
