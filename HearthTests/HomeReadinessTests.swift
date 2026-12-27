import XCTest
@testable import Hearth

/// The splash waits for `HomeStore.ready`, and a tile shows a device as unknown, never as it was last seen, until it reports.
@MainActor
final class HomeReadinessTests: XCTestCase {
    func testTheDemoHomeIsReadyAtOnce() {
        let store = HomeStore(backend: .demo(DemoHome()))
        XCTAssertTrue(store.ready)
        XCTAssertFalse(store.snapshot?.devices.contains(where: \.unknown) ?? true)
    }

    #if DEBUG
    func testAHomeNotHeardFromWaitsWithoutCallingDevicesUnavailable() async throws {
        let store = HomeStore(backend: .demo(DemoHome()))
        let reachable = Set(try XCTUnwrap(store.snapshot).devices.filter(\.available).map(\.id))
        store.delayReports(0.1)

        let waiting = try XCTUnwrap(store.snapshot)
        XCTAssertFalse(store.ready)
        XCTAssertTrue(waiting.devices.allSatisfy(\.unknown))
        XCTAssertEqual(Set(waiting.devices.filter(\.available).map(\.id)), reachable)

        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(store.ready)
        XCTAssertFalse(try XCTUnwrap(store.snapshot).devices.contains(where: \.unknown))
    }
    #endif

    /// Apple Home's reports are paced to one redraw per 100ms, so each waits that out.
    func testAppleHomeHoldsReadinessUntilItsDevicesReport() async throws {
        let store = HomeStore(backend: .demo(DemoHome()))
        let apple = FakeAppleHome()
        store.homeKit = apple
        XCTAssertFalse(store.ready)

        apple.settling = false
        apple.devices = [Self.appleLight(unknown: true)]
        try await Task.sleep(for: .milliseconds(150))
        store.homeKitChanged()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(try XCTUnwrap(store.snapshot).devices.contains { $0.id == "homekit:lamp" })
        XCTAssertFalse(store.ready)

        apple.devices = [Self.appleLight(unknown: false)]
        store.homeKitChanged()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(store.ready)
    }

    func testUnknownIsNeitherSentNorKept() throws {
        let light = Self.appleLight(unknown: true)
        let decoded = try JSONDecoder().decode(Device.self, from: JSONEncoder().encode(light))
        XCTAssertFalse(decoded.unknown)
        XCTAssertEqual(decoded, light.unknown(false))
    }

    func testAPlaceholderRestsAndClaimsNothing() throws {
        let light = Self.appleLight(unknown: true), placeholder = light.placeholder
        XCTAssertTrue(light.isOn)
        XCTAssertFalse(placeholder.isOn)
        XCTAssertTrue(placeholder.available)
        XCTAssertTrue(placeholder.unknown)
        XCTAssertEqual(placeholder.state.text, "Checking")

        let base = DeviceBase(id: "demo:door", integrationId: "demo", name: "Front door", available: false, unknown: true)
        let lock = Device.lock(Entity(base: base, state: Lock(state: "unlocked"))).placeholder
        XCTAssertTrue(lock.available)
        XCTAssertFalse(lock.state.active)
        XCTAssertEqual(TileIcons.stateSymbol(lock, icon: "lock"), TileIcons.symbol("lock"))
    }

    private static func appleLight(unknown: Bool) -> Device {
        let base = DeviceBase(id: "homekit:lamp", integrationId: Device.homeKitIntegration, name: "Lamp", available: true, unknown: unknown)
        return .light(Entity(base: base, state: Light(on: true, dimmable: true, brightness: 60, supportsColor: false)))
    }
}

@MainActor
private final class FakeAppleHome: HomeKitDeviceSource {
    var devices: [Device] = []
    var settling = true

    func send(_ device: Device, _ command: DeviceCommand) async throws {}
    func localized(_ snapshot: HomeSnapshot) -> HomeSnapshot { snapshot }
    func portable(_ layout: [SavedTile], stored: [SavedTile]) -> [SavedTile] { layout }
    func migrate(_ reported: HomeSnapshot) {}
    func resolve(_ link: String?, label: String?) -> String? { link }
    func link(_ id: String) -> String { id }
    func activityKey(_ id: String) -> String? { nil }
}
