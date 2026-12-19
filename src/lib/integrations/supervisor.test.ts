import { describe, expect, it } from "vitest";
import { homeAssistantToken } from "./home-assistant-auth";
import { SUPERVISOR_URL, isSupervisorConnection, needsSupervisorConnection, supervisorConnectionId } from "./supervisor";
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

  it("tells the Supervisor connection apart by its id", () => {
    expect(isSupervisorConnection(supervisorConnectionId("home-1"))).toBe(true);
    expect(isSupervisorConnection("3f2c9a40-0b7e-4d1a-9a55-1d2f7c8e6b10")).toBe(false);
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
