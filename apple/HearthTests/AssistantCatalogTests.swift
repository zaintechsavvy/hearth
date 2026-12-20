import XCTest
@testable import Hearth

final class AssistantCatalogTests: XCTestCase {
    private typealias F = AssistantFixtures

    func testAnAppleHomeTileAndItsTwinAreOneDeviceUnderTheTilesName() {
        let apple = F.fan("homekit:fan", "Zain bedroom fan", room: "Bedroom", homeKit: true)
        let twin = F.fan("ha:fan", "Zain bedroom fan", room: "Bedroom")
        let catalog = AssistantCatalog(F.home([apple, twin], tiles: [F.tile("homekit:fan", label: "Zain's fan")], twins: ["tile-homekit:fan": "ha:fan"]))
        XCTAssertEqual(catalog.devices.map(\.id), ["homekit:fan"])
        XCTAssertEqual(catalog.devices.first?.name, "Zain's fan")
        XCTAssertEqual(catalog.device("ha:fan")?.id, "homekit:fan")
    }

    func testTheTwinStandsInWhileTheTilesDeviceIsNotResponding() {
        let apple = F.fan("homekit:fan", "Desk fan", homeKit: true, available: false)
        let twin = F.fan("ha:fan", "Office desk fan")
        let catalog = AssistantCatalog(F.home([apple, twin], tiles: [F.tile("homekit:fan")], twins: ["tile-homekit:fan": "ha:fan"]))
        XCTAssertEqual(catalog.devices.map(\.id), ["ha:fan"])
        XCTAssertEqual(catalog.devices.first?.name, "Desk fan")
    }

    func testTheSameNameFromAppleHomeAndHomeAssistantIsOneDevicePreferringTheTiledOne() {
        let apple = F.fan("homekit:fan", "Zain bedroom fan", homeKit: true)
        let twin = F.fan("ha:fan", "Zain Bedroom Fan", room: "Bedroom")
        let catalog = AssistantCatalog(F.home([apple, twin], tiles: [F.tile("ha:fan")]))
        XCTAssertEqual(catalog.devices.map(\.id), ["ha:fan"])
        XCTAssertEqual(catalog.device("homekit:fan")?.id, "ha:fan")
    }

    func testATwinTurnedOffOnTheTileStaysItsOwnDevice() {
        let apple = F.fan("homekit:fan", "Fan", homeKit: true)
        let other = F.fan("ha:other", "Attic fan")
        let catalog = AssistantCatalog(F.home([apple, other], tiles: [F.tile("homekit:fan", twin: "")], twins: ["tile-homekit:fan": "ha:other"]))
        XCTAssertEqual(Set(catalog.devices.map(\.id)), ["homekit:fan", "ha:other"])
    }

    func testDistinctDevicesSharingANameAreToldApartByRoom() {
        let devices = [F.fan("ha:a", "Fan", room: "Bedroom"), F.fan("ha:b", "Fan", room: "Office"), F.fan("ha:c", "Desk fan", room: "Office")]
        XCTAssertEqual(AssistantCatalog(F.home(devices)).devices.count, 3)
        XCTAssertEqual(AssistantCatalog.labels(devices), ["Fan in the bedroom", "Fan in the office", "Desk fan"])
    }

    func testDevicesNothingTellsApartHaveNoLabels() {
        XCTAssertNil(AssistantCatalog.labels([F.fan("ha:a", "Fan", room: "Bedroom"), F.fan("ha:b", "Fan", room: "Bedroom")]))
    }

    func testChoosingFromTheQuestionsOptions() {
        let options = [F.fan("ha:a", "Ceiling fan", room: "Bedroom"), F.fan("ha:b", "Ceiling fan", room: "Office"), F.fan("ha:c", "Desk fan", room: "Office")]
        XCTAssertEqual(AssistantCatalog.choose("pick one", from: options)?.map(\.id), ["ha:a"])
        XCTAssertEqual(AssistantCatalog.choose("Doesn't matter", from: options)?.map(\.id), ["ha:a"])
        XCTAssertEqual(AssistantCatalog.choose("the second one", from: options)?.map(\.id), ["ha:b"])
        XCTAssertEqual(AssistantCatalog.choose("the last one", from: options)?.map(\.id), ["ha:c"])
        XCTAssertEqual(AssistantCatalog.choose("bedroom", from: options)?.map(\.id), ["ha:a"])
        XCTAssertEqual(AssistantCatalog.choose("the desk one", from: options)?.map(\.id), ["ha:c"])
        XCTAssertEqual(AssistantCatalog.choose("both in the office", from: options)?.map(\.id), ["ha:b", "ha:c"])
        XCTAssertEqual(AssistantCatalog.choose("all of them", from: options)?.count, 3)
        XCTAssertNil(AssistantCatalog.choose("office", from: options))
        XCTAssertNil(AssistantCatalog.choose("turn off all the lights", from: options))
        XCTAssertNil(AssistantCatalog.choose("okay, open the garage", from: options))
    }
}
