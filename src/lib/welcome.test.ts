import { describe, expect, it } from "vitest";
import { cityOfTimeZone, currentStep, greetingWords, nameFromEmail, needsWelcome, welcomeSteps } from "./welcome";

describe("first-run setup", () => {
  it("shows an owner every step, and the starting layout only once something is connected", () => {
    expect(welcomeSteps("owner", false)).toEqual(["name", "home", "connect"]);
    expect(welcomeSteps("owner", true)).toEqual(["name", "home", "connect", "start"]);
  });

  it("only asks someone who joined a home what to call them", () => {
    expect(welcomeSteps("member", true)).toEqual(["name"]);
    expect(welcomeSteps("guest", false)).toEqual(["name"]);
  });

  it("resumes at the step in the address, and starts over for one that is not there", () => {
    const steps = welcomeSteps("owner", false);
    expect(currentStep(steps, "connect")).toBe("connect");
    expect(currentStep(steps, "start")).toBe("name");
    expect(currentStep(steps, undefined)).toBe("name");
    expect(currentStep(welcomeSteps("member", false), "home")).toBe("name");
  });

  it("is only needed by an owner with an empty home who never finished it", () => {
    const fresh = { role: "owner" as const, onboardedAt: null, integrations: 0, cameras: 0, tiles: 0 };
    expect(needsWelcome(fresh)).toBe(true);
    expect(needsWelcome({ ...fresh, onboardedAt: new Date() })).toBe(false);
    expect(needsWelcome({ ...fresh, integrations: 1 })).toBe(false);
    expect(needsWelcome({ ...fresh, tiles: 3 })).toBe(false);
    expect(needsWelcome({ ...fresh, cameras: 1 })).toBe(false);
    expect(needsWelcome({ ...fresh, role: "member" })).toBe(false);
  });

  it("guesses a name from an email address", () => {
    expect(nameFromEmail("sam.lee@example.com")).toBe("Sam Lee");
    expect(nameFromEmail("ALEX_k+hearth@example.com")).toBe("Alex K");
    expect(nameFromEmail("1234@example.com")).toBe("Friend");
  });

  it("greets by the time of day", () => {
    expect([3, 9, 14, 20].map(greetingWords)).toEqual(["Good evening", "Good morning", "Good afternoon", "Good evening"]);
  });

  it("names a location after its time zone's city", () => {
    expect(cityOfTimeZone("America/Argentina/Buenos_Aires")).toBe("Buenos Aires");
    expect(cityOfTimeZone("UTC")).toBeNull();
  });
});
