import { z } from "zod";
import { IntegrationError } from "@/lib/integrations/types";
import type { SyncedBackground } from "@/lib/theme";
import type { DashboardPage } from "./layout";
import { uuid } from "@/lib/uuid";

export const MAX_PAGES = 12;
export const IMPORT_MODES = ["replace", "add"] as const;
export type ImportMode = (typeof IMPORT_MODES)[number];

const tile = z.looseObject({ id: z.string().min(1).max(300), kind: z.string().min(1).max(60), link: z.string().max(300).nullable(), size: z.string().max(10) });
const page = z.looseObject({ id: z.string().regex(/^[\w-]{1,100}$/), name: z.string().trim().min(1).max(30), layout: z.array(tile).max(500) });

/**
 * A file of the home's dashboards. Tiles and pages are checked only for what every version has, and keep any other
 * field, so a tile setting added later survives the round trip; `importLayout` checks each tile as the editor does.
 */
export const layoutExportSchema = z.object({
  hearth: z.literal("layout-export"),
  version: z.literal(1),
  exportedAt: z.iso.datetime(),
  pages: z.array(page).min(1).max(MAX_PAGES).refine(pages => new Set(pages.map(entry => entry.id)).size === pages.length, "Each page needs its own id."),
  background: z.looseObject({ wallpaper: z.string() }).nullable(),
});

export interface LayoutExport {
  hearth: "layout-export";
  version: 1;
  exportedAt: string;
  pages: DashboardPage[];
  background: Omit<SyncedBackground, "savedAt"> | null;
}

/** Pages as saved, without tiles from before tiles had a kind, and the background without when it was saved. */
export function buildExport(pages: DashboardPage[], background: SyncedBackground | null, now: Date): LayoutExport {
  return {
    hearth: "layout-export",
    version: 1,
    exportedAt: now.toISOString(),
    pages: pages.map(entry => ({ ...entry, layout: entry.layout.filter(saved => saved.kind !== undefined) })),
    background: background && { wallpaper: background.wallpaper, gradient: background.gradient, gradients: background.gradients, photo: background.photo },
  };
}

export function summarize({ pages }: { pages: { layout: unknown[] }[] }) {
  const tiles = pages.reduce((total, entry) => total + entry.layout.length, 0);
  return `${pages.length} ${pages.length === 1 ? "page" : "pages"}, ${tiles} ${tiles === 1 ? "tile" : "tiles"}`;
}

/** The pages after an import: the file's alone, or the file's after the current ones, renamed apart where ids clash. */
export function mergePages<P extends { id: string }>(current: P[], imported: P[], mode: ImportMode): P[] {
  if (mode === "replace") return imported;
  if (current.length + imported.length > MAX_PAGES) throw new IntegrationError(`You can have up to ${MAX_PAGES} pages. Delete some, or replace them all.`);
  const taken = new Set(current.map(entry => entry.id));
  return [...current, ...imported.map(entry => taken.has(entry.id) ? { ...entry, id: `page-${uuid()}` } : entry)];
}
