import { describe, expect, it } from "vitest";
import { DemoHome } from "./demo-home";

const find = (home: DemoHome, id: string) => home.read().devices.find(device => device.id === id)!;

describe("the browser's demo home", () => {
  it("opens on a laid out dashboard of its own devices", () => {
    const home = new DemoHome(0);
    const { layout, integrations, devices } = home.read();
    expect(integrations).toEqual([expect.objectContaining({ id: "demo", kind: "demo", ok: true })]);
    expect(layout.length).toBeGreaterThan(10);
    expect(layout.slice(0, 3).map(tile => "kind" in tile && tile.kind)).toEqual(["lock", "thermostat", "cover"]);
    const ids = new Set(devices.map(device => device.id));
    expect(layout.every(tile => !("link" in tile) || tile.link === null || ids.has(tile.link))).toBe(true);
  });

  it("applies a command at once, logs it, and tells its readers", () => {
    const home = new DemoHome(0);
    const before = home.read();
    let told = 0;
    home.subscribe(() => told++);
    home.send(find(home, "demo:porch"), { type: "power", on: true }, 1000);
    expect(find(home, "demo:porch")).toMatchObject({ on: true });
    expect(home.read()).not.toBe(before);
    expect(home.recent()[0]).toMatchObject({ name: "Porch light", what: "turned on", by: "You" });
    expect(told).toBe(1);
  });

  it("finishes the garage door as the simulation moves on", () => {
    const home = new DemoHome(0);
    home.send(find(home, "demo:garage"), { type: "cover", action: "open" }, 0);
    home.tick(5000);
    expect(find(home, "demo:garage")).toMatchObject({ state: "open" });
    expect(home.recent()[0]).toMatchObject({ name: "Garage door", what: "opened" });
  });

  it("refuses a wrong alarm code the way the real demo does", () => {
    const home = new DemoHome(0);
    home.send(find(home, "demo:alarm"), { type: "alarm", action: "arm", mode: "away" }, 0);
    expect(() => home.send(find(home, "demo:alarm"), { type: "alarm", action: "disarm", code: "0000" }, 10)).toThrow(/1234/);
  });

  it("keeps layout edits, renames, and widget items in memory", () => {
    const home = new DemoHome(0);
    home.saveLayout([]);
    home.rename("demo:porch", { name: "Front porch", room: "Garden" });
    const id = home.saveItem("note", { text: "Back at six" });
    home.changeItem(id, () => ({ text: "Back at seven" }) as never);
    expect(home.read().layout).toEqual([]);
    expect(find(home, "demo:porch")).toMatchObject({ name: "Front porch", room: "Garden" });
    expect(home.read().rooms).toContain("Garden");
    expect(home.read().widgets).toEqual([expect.objectContaining({ id, data: { text: "Back at seven" } })]);
    home.removeItem(id);
    expect(home.read().widgets).toEqual([]);
  });

  it("keeps pages and rooms in memory", () => {
    const home = new DemoHome(0);
    expect(home.read().pages.map(page => page.name)).toEqual(["Home", "Night", "Climate"]);
    const id = home.addPage("Kids");
    home.renamePage(id, "Playroom");
    home.movePage(id, -1);
    home.saveLayout([{ id: "t", kind: "weather", link: null, size: "2x2" }], id);
    expect(home.read().pages.map(page => page.name)).toEqual(["Home", "Night", "Playroom", "Climate"]);
    expect(home.read().pages[2].layout).toHaveLength(1);
    home.deletePage(id);
    expect(home.read().pages.map(page => page.id)).toEqual(["home", "night", "climate"]);

    home.addRoom("Nursery");
    home.renameRoom("Kitchen", "Galley");
    expect(find(home, "demo:coffee").room).toBe("Galley");
    home.reorderRooms(["Nursery", ...home.read().rooms.filter(room => room !== "Nursery")]);
    expect(home.read().rooms[0]).toBe("Nursery");
    home.removeRoom("Galley");
    expect(find(home, "demo:coffee").room).toBeNull();
    expect(home.read().rooms).not.toContain("Galley");
  });
});
