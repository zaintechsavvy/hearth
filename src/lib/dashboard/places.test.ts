import { describe, expect, it } from "vitest";
import type { DashboardPage, TileConfig, TileSource } from "./layout";
import { movedRoomOrder, placesOf, roomSource, roomTiles, type PlaceHome } from "./places";

const fan = (id: string): TileConfig => ({ id: `tile-${id}`, kind: "fan", link: id, size: "2x1" });
const sources: TileSource[] = ["ha:lamp", "ha:fan", "ha:kettle", "ha:garage"].map(id => ({ id, kind: "fan" }));

function home(): PlaceHome {
  const pages: DashboardPage[] = [
    { id: "home", name: "Home", layout: [fan("ha:lamp"), { ...fan("ha:kettle"), when: { screen: "phone" as const } }] },
    { id: "night", name: "Night", layout: [fan("ha:fan"), { id: "tile-lamp-again", kind: "fan", link: "ha:lamp", size: "2x1" }] },
    { id: "fans", name: "Fans", layout: [fan("ha:fan")] },
  ];
  return {
    pages,
    rooms: ["Kitchen", "Bedroom", "Garage", "Nursery"],
    devices: [{ id: "ha:lamp", room: "Bedroom" }, { id: "ha:fan", room: "Bedroom" }, { id: "ha:kettle", room: "Kitchen" }, { id: "ha:garage", room: "Garage" }],
  };
}

const names = (screen: "phone" | "tablet", open: string | null = null) => placesOf(home(), sources, screen, open).map(place => place.name);

describe("placesOf", () => {
  it("lists the pages, then the rooms with something to show", () => {
    expect(names("phone")).toEqual(["Home", "Night", "Fans", "Kitchen", "Bedroom", "Nursery"]);
    expect(names("tablet")).toEqual(["Home", "Night", "Fans", "Bedroom", "Nursery"]);
    expect(names("tablet", "Garage")).toEqual(["Home", "Night", "Fans", "Bedroom", "Garage", "Nursery"]);
  });

  it("tells pages from rooms", () => {
    expect(placesOf(home(), sources, "tablet", null).map(place => place.kind)).toEqual(["page", "page", "page", "room", "room"]);
  });
});

describe("roomTiles", () => {
  it("gathers each device once from every page, in page order", () => {
    const tiles = roomTiles("Bedroom", home(), sources, "tablet");
    expect(tiles.map(item => item.tile.id)).toEqual(["tile-ha:lamp", "tile-ha:fan"]);
    expect(tiles.map(item => item.page)).toEqual(["home", "night"]);
  });

  it("leaves out tiles meant for another kind of screen", () => {
    expect(roomTiles("Kitchen", home(), sources, "tablet")).toEqual([]);
    expect(roomTiles("Kitchen", home(), sources, "phone").map(item => item.tile.id)).toEqual(["tile-ha:kettle"]);
  });
});

describe("roomSource", () => {
  it("opens the page holding most of the room, the first on a tie", () => {
    expect(roomSource("Bedroom", home(), sources, "tablet")).toBe("home");
    expect(roomSource("Kitchen", home(), sources, "phone")).toBe("home");
    expect(roomSource("Nursery", home(), sources, "tablet")).toBeNull();
  });

  it("prefers a later page that holds more", () => {
    const more = home();
    more.pages[2].layout.push({ id: "tile-lamp-fans", kind: "fan", link: "ha:lamp", size: "2x1" });
    more.pages[0].layout = [];
    expect(roomSource("Bedroom", more, sources, "tablet")).toBe("night");
  });
});

describe("movedRoomOrder", () => {
  it("moves a room past the next one shown", () => {
    expect(movedRoomOrder(["Kitchen", "Bedroom", "Garage", "Nursery"], ["Bedroom", "Nursery"], "Bedroom", 1)).toEqual(["Kitchen", "Garage", "Nursery", "Bedroom"]);
    expect(movedRoomOrder(["Kitchen", "Bedroom", "Garage", "Nursery"], ["Bedroom", "Nursery"], "Nursery", -1)).toEqual(["Kitchen", "Nursery", "Bedroom", "Garage"]);
    expect(movedRoomOrder(["Kitchen", "Bedroom"], ["Kitchen", "Bedroom"], "Kitchen", -1)).toBeNull();
  });
});
