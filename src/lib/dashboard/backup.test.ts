import { describe, expect, it } from "vitest";
import type { SyncedBackground } from "@/lib/theme";
import { buildExport, layoutExportSchema, mergePages, summarize } from "./backup";
import type { DashboardPage, TileConfig } from "./layout";

const light: TileConfig = { id: "tile-1", kind: "light", link: "ha:light.kitchen", size: "1x2", icon: "lamp", options: { glow: true }, at: { 4: { column: 0, row: 0 } } };
const weather: TileConfig = { id: "tile-2", kind: "weather", link: null, size: "2x2" };
const gone: TileConfig = { id: "tile-3", kind: "switch", link: "ha:switch.removed", size: "1x1" };
const pages: DashboardPage[] = [
  { id: "home", name: "Home", layout: [light, weather, { id: "ha:fan.old", size: "1x1" }] },
  { id: "page-kitchen", name: "Kitchen", layout: [gone, { ...weather, id: "tile-4", future: { shown: "when-home" } } as TileConfig] },
];
const background: SyncedBackground = { wallpaper: "lake", gradient: null, gradients: [], photo: null, savedAt: 1_700_000_000_000 };
const page = (id: string): DashboardPage => ({ id, name: id, layout: [] });

describe("layout export", () => {
  it("survives a round trip through JSON, keeping fields it does not know", () => {
    const file = buildExport(pages, background, new Date("2026-12-12T10:00:00Z"));
    const parsed = layoutExportSchema.parse(JSON.parse(JSON.stringify(file)));
    expect(parsed).toEqual(file);
    expect(parsed.pages[1].layout[1]).toMatchObject({ future: { shown: "when-home" } });
    expect(parsed.pages[1].layout[0]).toEqual(gone);
  });

  it("leaves out tiles from before tiles had a kind, and when the background was saved", () => {
    const file = buildExport(pages, background, new Date());
    expect(file.pages[0].layout.map(tile => tile.id)).toEqual(["tile-1", "tile-2"]);
    expect(file.background).toEqual({ wallpaper: "lake", gradient: null, gradients: [], photo: null });
    expect(buildExport(pages, null, new Date()).background).toBeNull();
  });

  it("counts what an import brings", () => {
    expect(summarize(buildExport(pages, null, new Date()))).toBe("2 pages, 4 tiles");
    expect(summarize({ pages: [{ id: "home", name: "Home", layout: [light] }] })).toBe("1 page, 1 tile");
  });

  it("refuses files that are not a version 1 layout export", () => {
    const file = buildExport(pages, background, new Date());
    expect(layoutExportSchema.safeParse({ ...file, version: 2 }).success).toBe(false);
    expect(layoutExportSchema.safeParse({ ...file, hearth: "something-else" }).success).toBe(false);
    expect(layoutExportSchema.safeParse({ ...file, pages: [] }).success).toBe(false);
    expect(layoutExportSchema.safeParse({ ...file, pages: [page("home"), page("home")] }).success).toBe(false);
    expect(layoutExportSchema.safeParse({ ...file, pages: [{ ...page("home"), layout: [{ id: "tile-1" }] }] }).success).toBe(false);
  });
});

describe("mergePages", () => {
  it("replaces every page with the file's", () => {
    expect(mergePages([page("home"), page("page-a")], [page("page-b")], "replace")).toEqual([page("page-b")]);
  });

  it("adds the file's pages after the current ones, giving clashing pages a new id", () => {
    const next = mergePages([page("home"), page("page-a")], [page("home"), page("page-b")], "add");
    expect(next.map(entry => entry.name)).toEqual(["home", "page-a", "home", "page-b"]);
    expect(new Set(next.map(entry => entry.id)).size).toBe(4);
    expect(next[3].id).toBe("page-b");
  });

  it("refuses to add past the page limit", () => {
    const many = Array.from({ length: 10 }, (_, index) => page(`page-${index}`));
    expect(() => mergePages(many, [page("x"), page("y"), page("z")], "add")).toThrow("up to 12 pages");
    expect(mergePages(many, [page("x"), page("y")], "add")).toHaveLength(12);
  });
});
