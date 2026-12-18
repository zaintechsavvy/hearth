import { beforeAll, describe, expect, it } from "vitest";

beforeAll(() => { process.env.BETTER_AUTH_SECRET = "test-secret-that-is-long-enough-for-tests"; });

describe("seal", () => {
  it("round trips and never stores plaintext", async () => {
    const { seal, unseal } = await import("./crypto");
    const token = seal({ token: "hunter2" });
    expect(token).not.toContain("hunter2");
    expect(unseal(token)).toEqual({ token: "hunter2" });
  });

  it("rejects tampered values", async () => {
    const { seal, unseal } = await import("./crypto");
    const [version, iv, tag, data] = seal("x").split(".");
    const flipped = `${data[0] === "A" ? "B" : "A"}${data.slice(1)}`;
    expect(() => unseal([version, iv, tag, flipped].join("."))).toThrow();
  });
});

describe("webhookToken", () => {
  it("names its home and is refused once altered", async () => {
    const { webhookHome, webhookToken } = await import("./crypto");
    const token = webhookToken("home-1");
    expect(webhookHome(token)).toBe("home-1");
    expect(webhookHome(token.replace("home-1", "home-2"))).toBeNull();
    expect(webhookHome(`${token}x`)).toBeNull();
    expect(webhookHome("nodot")).toBeNull();
  });
});

describe("unsealOrNull", () => {
  it("is null for a value sealed under another secret", async () => {
    const { seal, unsealOrNull } = await import("./crypto");
    const sealed = seal({ token: "a" });
    expect(unsealOrNull(sealed)).toEqual({ token: "a" });
    const [version, iv, tag, data] = sealed.split(".");
    expect(unsealOrNull([version, iv, tag.replace(/^./, c => c === "A" ? "B" : "A"), data].join("."))).toBeNull();
    expect(unsealOrNull("nonsense")).toBeNull();
  });
});
