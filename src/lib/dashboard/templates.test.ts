import { describe, expect, it } from "vitest";
import { arrange } from "./placement";
import { isWidget, orphanTiles, resolveLayout, SIZE_OPTIONS, spanOf, withoutOrphanTiles } from "./layout";
import { TEMPLATES, templateTiles, type TemplateId } from "./templates";

const template = (id: TemplateId) => TEMPLATES.find(item => item.id === id)!;

describe("templateTiles", () => {
  it("places a slot tile for each device the template wants, keeping its size and cell", () => {
    const tiles = templateTiles(template("home"));
    expect(tiles[0]).toMatchObject({ kind: "lock", link: "slot:lock", size: "2x2", at: { 8: { column: 0, row: 0 } } });
    expect(tiles[1]).toMatchObject({ kind: "thermostat", link: "slot:thermostat", size: "4x2", at: { 8: { column: 2, row: 0 } } });
    expect(tiles.find(tile => tile.kind === "activity")).toMatchObject({ link: null, size: "2x2" });
    expect(tiles.filter(tile => tile.kind === "camera").map(tile => [tile.link, tile.size])).toEqual([["slot:camera", "4x2"], ["slot:camera", "4x2"]]);
  });

  it("links every device tile to a slot of its own kind, at a size that kind has", () => {
    for (const item of TEMPLATES) {
      for (const tile of templateTiles(item)) {
        expect(tile.link).toBe(isWidget(tile.kind) ? null : `slot:${tile.kind}`);
        expect(SIZE_OPTIONS[tile.kind].some(option => option.size === tile.size)).toBe(true);
      }
    }
  });

  it("keeps slot tiles through orphan filtering and layout resolving", () => {
    const tiles = templateTiles(template("security"));
    expect(withoutOrphanTiles(tiles, new Set())).toEqual(tiles);
    expect(orphanTiles(tiles, new Set())).toEqual([]);
    expect(resolveLayout(tiles, [])).toEqual(tiles);
  });

  it("lays every template out without overlaps at each grid width", () => {
    for (const item of TEMPLATES) {
      const tiles = templateTiles(item);
      for (const columns of [8, 6, 4] as const) {
        const cells = arrange(tiles.map(tile => tile.id), id => spanOf(tiles.find(tile => tile.id === id)!.size), columns, id => tiles.find(tile => tile.id === id)?.at?.[columns]);
        const taken = new Set<string>();
        for (const tile of tiles) {
          const { column, row } = cells.get(tile.id)!, span = spanOf(tile.size);
          for (let r = row; r < row + span.rows; r++) for (let c = column; c < column + Math.min(span.columns, columns); c++) {
            expect(taken.has(`${c}:${r}`)).toBe(false);
            taken.add(`${c}:${r}`);
          }
        }
      }
    }
  });
});
