import { describe, expect, it } from "vitest";
import { homeAssistantToken } from "./home-assistant-auth";
import { SUPERVISOR_URL, needsSupervisorConnection } from "./supervisor";
import { IntegrationError } from "./types";

const ADD_ON = { SUPERVISOR_TOKEN: "supervisor-token" };

describe("connecting the Home Assistant the add-on runs in", () => {
  it("connects a home with no Home Assistant when running as an add-on", () => {
    expect(needsSupervisorConnection([], ADD_ON)).toBe(true);
    expect(needsSupervisorConnection(["matter", "jellyfin"], ADD_ON)).toBe(true);
  });

  it("leaves a home that already has a Home Assistant alone", () => {
    expect(needsSupervisorConnection(["home-assistant"], ADD_ON)).toBe(false);
    expect(needsSupervisorConnection(["matter", "home-assistant"], ADD_ON)).toBe(false);
  });

  it("does nothing outside the add-on", () => {
    expect(needsSupervisorConnection([], {})).toBe(false);
    expect(needsSupervisorConnection([], { SUPERVISOR_TOKEN: "" })).toBe(false);
  });

  it("reads the Supervisor token when a request needs it, and says why when it is gone", async () => {
    const token = homeAssistantToken({ url: SUPERVISOR_URL, supervisor: true });
    process.env.SUPERVISOR_TOKEN = "later";
    await expect(token()).resolves.toBe("later");
    delete process.env.SUPERVISOR_TOKEN;
    await expect(token()).rejects.toBeInstanceOf(IntegrationError);
  });
});
