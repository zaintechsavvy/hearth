import { describe, expect, it } from "vitest";
import type { Device } from "@/lib/devices/types";
import { appleHomeActivity, appleHomeKey, homeKitTwin, tileTwins, type Hardware } from "./apple-home";
import { tileNames, type SavedTile, type TileKind } from "./layout";

const light = (id: string, name: string, room: string | null, more: Partial<Device> = {}) => ({ kind: "light", id, integrationId: "ha", name, room, available: true, on: false, dimmable: false, brightness: 0, supportsColor: false, color: null, colorMode: null, temperatureRange: null, temperature: null, ...more }) as Device;
const fan = (id: string, name: string, room: string | null) => ({ kind: "fan", id, integrationId: "ha", name, room, available: true, on: false, adjustable: false, speed: 0 }) as Device;
const ids = "homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C:1A2B3C4D-0D3E-4F5A-9B8C-7D6E5F4A3B2C";
const link = `${ids}?name=Hue%20lamp%202&room=Den&home=Home`;
const lamp = light("ha:light.lamp", "Hue lamp 2", "Den");
const twin = (link: string, kind: TileKind, devices: Device[], hardware: Hardware[] = [], options?: { twin?: string }) => homeKitTwin({ link, kind, options }, devices, hardware);

describe("homeKitTwin by name", () => {
  it("is the one device of a like kind with the accessory's name in its room, by the integration's names or Hearth's", () => {
    expect(twin(link, "light", [lamp, light("ha:light.other", "Hue lamp 2", "Kitchen")])).toBe(lamp);
    expect(twin(link, "switch", [lamp])).toBe(lamp);
    const renamed = light("ha:light.lamp", "Reading lamp", "Study", { sourceName: "hue lamp 2", sourceRoom: "Den" });
    expect(twin(link, "light", [renamed])).toBe(renamed);
  });

  it("is none when the match is not clear", () => {
    expect(twin(link, "light", [lamp, light("ha:light.lamp_b", "Hue lamp 2", "Den")])).toBeUndefined();
    expect(twin(link, "light", [light("ha:light.lamp", "Hue lamp 2", null)])).toBeUndefined();
    expect(twin(link, "lock", [lamp])).toBeUndefined();
    expect(twin(link, "light", [{ ...lamp, auxiliary: true }])).toBeUndefined();
    expect(twin("homekit:6F1C2B4A-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Hue%20lamp%202&room=Den", "light", [lamp])).toBeUndefined();
  });

  it("takes the service's name for an accessory with several", () => {
    const strip = `${ids}?name=Strip&service=Strip%20outlet%201&type=47&room=Den`;
    const outlet = light("ha:light.strip_1", "Strip outlet 1", "Den");
    expect(twin(strip, "switch", [lamp, outlet])).toBe(outlet);
  });
});

describe("homeKitTwin by hardware", () => {
  /** The owner's case: named one thing in Apple Home and another in Home Assistant, which has it through HomeKit Controller. */
  const appleFan = `${ids}?name=Bedroom%20fan&room=Bedroom&home=Home&serial=SN-88412&maker=Acme&model=F2`;
  const ceiling = fan("ha:fan.ceiling", "Ceiling fan", "Primary bedroom");
  const ceilingLight = light("ha:light.ceiling", "Ceiling fan light", "Primary bedroom");
  const hardware: Hardware[] = [
    { id: "ha:fan.ceiling", device: "d1", serial: "SN-88412", manufacturer: "Acme", model: "F2" },
    { id: "ha:light.ceiling", device: "d1", serial: "SN-88412", manufacturer: "Acme", model: "F2" },
    { id: "ha:light.lamp", device: "d2", serial: "LMP-1", manufacturer: "Signify", model: "A19" },
  ];

  it("is the device of a like kind with the accessory's serial number, whatever either is called", () => {
    expect(twin(appleFan, "fan", [ceiling, ceilingLight, lamp], hardware)).toBe(ceiling);
    expect(twin(appleFan.replace("SN-88412", "sn-88412%20"), "fan", [ceiling, ceilingLight, lamp], hardware)).toBe(ceiling);
  });

  it("is the entity whose id Home Assistant's HomeKit Bridge gave as the serial number", () => {
    expect(twin(`${ids}?name=Bedroom%20fan&serial=fan.ceiling&maker=Home%20Assistant`, "fan", [ceiling, lamp])).toBe(ceiling);
  });

  it("tells devices sharing a serial number apart by maker and model, then by name, and falls back to names alone", () => {
    const shared: Hardware[] = [...hardware, { id: "ha:fan.other", device: "d3", serial: "SN-88412", manufacturer: "Other", model: "X" }];
    const other = fan("ha:fan.other", "Porch fan", "Porch");
    expect(twin(appleFan, "fan", [ceiling, other], shared)).toBe(ceiling);
    const clones: Hardware[] = [{ id: "ha:fan.a", device: "a", serial: "1234", manufacturer: null, model: null }, { id: "ha:fan.b", device: "b", serial: "1234", manufacturer: null, model: null }];
    const [a, b] = [fan("ha:fan.a", "Bedroom fan", "Upstairs"), fan("ha:fan.b", "Hall fan", "Hall")];
    expect(twin(`${ids}?name=Bedroom%20fan&room=Bedroom&serial=1234`, "fan", [a, b], clones)).toBe(a);
    expect(twin(`${ids}?name=Bedroom%20fan&room=Bedroom&serial=NOPE`, "fan", [fan("ha:fan.c", "Bedroom fan", "Bedroom")], hardware)?.id).toBe("ha:fan.c");
  });

  it("is the device picked on the tile, or none when None was picked", () => {
    expect(twin(appleFan, "fan", [ceiling, lamp], hardware, { twin: lamp.id })).toBe(lamp);
    expect(twin(appleFan, "fan", [ceiling, lamp], hardware, { twin: "" })).toBeUndefined();
  });

  it("names the twin by its Apple Home tile, whether matched or picked, unless another tile names that device otherwise", () => {
    const page = (...layout: SavedTile[]) => ({ layout });
    const pages = [page({ id: "t1", kind: "fan", link: appleFan, size: "2x1", label: "Zain's fan" }, { id: "t2", kind: "light", link, size: "2x1", label: "Reading lamp", options: { twin: lamp.id } })];
    const twins = tileTwins(pages, [ceiling, lamp], hardware);
    expect(twins).toEqual({ t1: ceiling.id, t2: lamp.id });
    expect(tileNames(pages, twins)).toEqual(new Map([[ceiling.id, "Zain's fan"], [lamp.id, "Reading lamp"]]));
    expect(tileNames([page({ id: "t2", kind: "light", link, size: "2x1", label: "Reading lamp" }, { id: "t3", kind: "light", link: lamp.id, size: "2x1", label: "Desk lamp" })], { t2: lamp.id })).toEqual(new Map());
  });
});

describe("appleHomeActivity", () => {
  it("keys a device by its names, the same on every phone, and gives its tile's name and mute", () => {
    const other = "homekit:AAAAAAAA-0D3E-4F5A-9B8C-7D6E5F4A3B2C:BBBBBBBB-0D3E-4F5A-9B8C-7D6E5F4A3B2C?name=Hue%20Lamp%202&room=Den&home=Home&serial=X";
    expect(appleHomeKey(other)).toBe(appleHomeKey(link));
    const { names, quiet } = appleHomeActivity([{ layout: [{ id: "t1", kind: "light", link, size: "2x1", label: "Reading lamp", options: { quiet: true } }] }]);
    expect(names.get(appleHomeKey(other)!)).toEqual({ name: "Reading lamp", room: "Den" });
    expect(quiet).toEqual(new Set([appleHomeKey(link)]));
  });
});
