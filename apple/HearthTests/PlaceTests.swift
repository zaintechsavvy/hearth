import XCTest
@testable import Hearth

/// The dashboard's places: pages, then rooms gathered from every page.
final class PlaceTests: XCTestCase {
    private typealias F = AssistantFixtures

    private func home() -> HomeSnapshot {
        let devices = [F.fan("ha:lamp", "Lamp", room: "Bedroom"), F.fan("ha:fan", "Fan", room: "Bedroom"), F.fan("ha:kettle", "Kettle", room: "Kitchen"), F.fan("ha:garage", "Garage fan", room: "Garage")]
        var phoneOnly = F.tile("ha:kettle")
        phoneOnly.when = TileWhen(screen: "phone")
        var snapshot = F.home(devices, tiles: [F.tile("ha:lamp"), phoneOnly])
        snapshot.pages.append(DashboardPage(id: "night", name: "Night", layout: [F.tile("ha:fan"), SavedTile(id: "tile-lamp-again", kind: "fan", link: "ha:lamp", size: TileSize(2, 1))]))
        snapshot.pages.append(DashboardPage(id: "fans", name: "Fans", layout: [F.tile("ha:fan")]))
        snapshot.rooms = ["Kitchen", "Bedroom", "Garage", "Nursery"]
        return snapshot
    }

    func testRoomsFollowPagesAndLeaveOutThoseWithNothingToShow() {
        XCTAssertEqual(Place.all(home(), screen: "phone", open: nil).map(\.name), ["Home", "Night", "Fans", "Kitchen", "Bedroom", "Nursery"])
        XCTAssertEqual(Place.all(home(), screen: "tablet", open: nil).map(\.name), ["Home", "Night", "Fans", "Bedroom", "Nursery"])
        XCTAssertEqual(Place.all(home(), screen: "tablet", open: "Garage").map(\.name), ["Home", "Night", "Fans", "Bedroom", "Garage", "Nursery"])
    }

    func testARoomGathersEachDeviceOnceFromEveryPage() {
        let tiles = Place.tiles(in: "Bedroom", home(), screen: "tablet")
        XCTAssertEqual(tiles.map(\.tile.id), ["tile-ha:lamp", "tile-ha:fan"])
        XCTAssertEqual(tiles.map(\.page), ["home", "night"])
    }

    func testEditingARoomOpensThePageHoldingMostOfIt() {
        XCTAssertEqual(Place.source(of: "Bedroom", home(), screen: "tablet"), "home")
        XCTAssertEqual(Place.source(of: "Kitchen", home(), screen: "phone"), "home")
        XCTAssertNil(Place.source(of: "Nursery", home(), screen: "tablet"))
    }
}
