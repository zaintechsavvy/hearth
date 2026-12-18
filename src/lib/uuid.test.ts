import { afterEach, describe, expect, it, vi } from "vitest";
import { uuid } from "./uuid";

describe("uuid", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("makes a v4 id where randomUUID is missing, as on a plain http address", () => {
    const { getRandomValues } = globalThis.crypto;
    vi.stubGlobal("crypto", { getRandomValues: getRandomValues.bind(globalThis.crypto) });
    expect(uuid()).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
  });
});
