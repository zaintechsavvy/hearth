import XCTest
@testable import Hearth

final class WallSettingsTests: XCTestCase {
    private func decode(_ json: String) throws -> WallSettings { try JSONDecoder().decode(WallSettings.self, from: Data(json.utf8)) }

    func testFreshSettingsNeverDim() throws {
        let fresh = try decode(#"{"enabled":true}"#)
        XCTAssertFalse(fresh.dimAtNight)
        XCTAssertEqual(fresh.clockBrightness, 1)
        XCTAssertFalse(fresh.isNight(try XCTUnwrap(Calendar.current.date(bySettingHour: 2, minute: 0, second: 0, of: Date()))))
        XCTAssertEqual(fresh.restBrightness(night: false), 1)
    }

    func testSavedDimmingIsKept() throws {
        let saved = try decode(#"{"enabled":true,"dimAtNight":true,"clockBrightness":0.6,"dimLevel":0.4}"#)
        XCTAssertTrue(saved.dimAtNight)
        XCTAssertEqual(saved.clockBrightness, 0.6)
        XCTAssertEqual(saved.dimLevel, 0.4)
    }

    private func base(_ id: String) -> DeviceBase { DeviceBase(id: id, integrationId: "test", name: id, room: nil, available: true) }
    private var garage: Device { .cover(Entity(base: base("garage"), state: Cover(coverClass: "garage", state: "closed", position: nil, canStop: false, canSetPosition: false))) }
    private var lock: Device { .lock(Entity(base: base("lock"), state: Lock(state: "locked"))) }
    private var window: Device { .binarySensor(Entity(base: base("window"), state: BinarySensor(sensorClass: "window", active: false))) }
    private var hall: Device { .binarySensor(Entity(base: base("hall"), state: BinarySensor(sensorClass: "motion", active: false))) }
    private var porch: Device { .binarySensor(Entity(base: base("porch"), state: BinarySensor(sensorClass: "occupancy", active: false))) }
    private var bell: Device { .event(Entity(base: base("bell"), state: Event(eventClass: "doorbell"))) }
    private var thermometer: Device { .sensor(Entity(base: base("thermometer"), state: Sensor(sensorClass: "temperature", value: nil, unit: nil))) }
    private var devices: [Device] { [garage, lock, window, hall, porch, bell, thermometer] }

    func testWithoutAListEntriesTickedSensorsAndTheDoorbellWake() throws {
        XCTAssertEqual(try decode(#"{"wakeSensors":["hall"]}"#).waking(devices), ["garage", "lock", "window", "hall", "bell"])
        XCTAssertEqual(try decode(#"{"doorbellCall":false}"#).waking(devices), ["garage", "lock", "window"])
    }

    func testASavedListIsKept() throws {
        let saved = try decode(#"{"wakeOn":["garage"],"wakeSensors":["hall"]}"#)
        XCTAssertEqual(saved.waking(devices), ["garage"])
        var edited = WallSettings()
        edited.wakeOn = []
        XCTAssertEqual(try JSONDecoder().decode(WallSettings.self, from: JSONEncoder().encode(edited)).waking(devices), [])
    }

    func testOnlyATickedDeviceWakes() {
        let settings = WallSettings()
        let chosen: Set = ["garage", "hall"]
        XCTAssertTrue(settings.wakes(garage, from: "off", to: "on", chosen: chosen))
        XCTAssertTrue(settings.wakes(garage, from: "on", to: "off", chosen: chosen))
        XCTAssertFalse(settings.wakes(lock, from: "off", to: "on", chosen: chosen))
        XCTAssertTrue(settings.wakes(hall, from: "off", to: "on", chosen: chosen))
        XCTAssertFalse(settings.wakes(hall, from: "on", to: "off", chosen: chosen))
        XCTAssertFalse(settings.wakes(thermometer, from: "off", to: "on", chosen: ["thermometer"]))
    }
}
