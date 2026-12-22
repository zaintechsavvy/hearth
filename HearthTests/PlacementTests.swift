import XCTest
@testable import Hearth

/// Where tiles land when one is dragged and let go.
final class PlacementTests: XCTestCase {
    private let spans = [
        "lock": TileSize(2, 2), "thermostat": TileSize(4, 2), "garage": TileSize(2, 2),
        "chandelier": TileSize(2, 2), "fan": TileSize(1, 1), "side": TileSize(1, 1), "activity": TileSize(2, 2),
    ]
    private let tablet = [
        "lock": Cell(column: 0, row: 0), "thermostat": Cell(column: 2, row: 0), "garage": Cell(column: 6, row: 0),
        "chandelier": Cell(column: 0, row: 2), "fan": Cell(column: 2, row: 2), "side": Cell(column: 3, row: 2), "activity": Cell(column: 4, row: 2),
    ]

    private func plan(_ cells: [String: Cell], _ id: String, over: Cell, landing: Cell, columns: Int = 8, packed: Bool = false) -> [String: Cell] {
        Placement.plan(cells, id: id, over: over, landing: landing, spans: spans, columns: columns, packed: packed)
    }

    private func moved(_ from: [String: Cell], _ to: [String: Cell]) -> Set<String> { Set(to.filter { from[$0.key] != $0.value }.keys) }

    func testATileOfTheSameSizeTradesPlacesAndNothingElseMoves() {
        let next = plan(tablet, "lock", over: Cell(column: 7, row: 1), landing: Cell(column: 6, row: 0))
        XCTAssertEqual(next["lock"], Cell(column: 6, row: 0))
        XCTAssertEqual(next["garage"], Cell(column: 0, row: 0))
        XCTAssertEqual(moved(tablet, next), ["lock", "garage"])
    }

    func testTheTileUnderTheFingerDecidesEvenWhenTheCornerIsOff() {
        let next = plan(tablet, "lock", over: Cell(column: 6, row: 0), landing: Cell(column: 5, row: 0))
        XCTAssertEqual(moved(tablet, next), ["lock", "garage"])
        XCTAssertEqual(moved(tablet, plan(tablet, "fan", over: Cell(column: 3, row: 2), landing: Cell(column: 3, row: 2))), ["fan", "side"])
    }

    func testADifferentSizeOrAnEmptySpotMovesOnce() {
        let onto = plan(tablet, "lock", over: Cell(column: 4, row: 0), landing: Cell(column: 4, row: 0))
        XCTAssertEqual(onto, Placement.move(tablet, id: "lock", to: Cell(column: 4, row: 0), spans: spans, columns: 8))
        let empty = plan(tablet, "fan", over: Cell(column: 6, row: 3), landing: Cell(column: 6, row: 3))
        XCTAssertEqual(moved(tablet, empty), ["fan"])
    }

    func testHoveringItsOwnPlaceChangesNothing() {
        XCTAssertEqual(plan(tablet, "lock", over: Cell(column: 1, row: 1), landing: Cell(column: 0, row: 0)), tablet)
        XCTAssertEqual(plan(tablet, "lock", over: Cell(column: 1, row: 1), landing: Cell(column: 0, row: 0), packed: true), tablet)
    }

    func testAPhoneSwapLeavesTheThermostatWhereItIs() {
        let phone = ["lock": Cell(column: 0, row: 0), "garage": Cell(column: 2, row: 0), "thermostat": Cell(column: 0, row: 2), "fan": Cell(column: 0, row: 4)]
        let next = plan(phone, "lock", over: Cell(column: 2, row: 1), landing: Cell(column: 2, row: 0), columns: 4, packed: true)
        XCTAssertEqual(next["lock"], Cell(column: 2, row: 0))
        XCTAssertEqual(next["garage"], Cell(column: 0, row: 0))
        XCTAssertEqual(moved(phone, next), ["lock", "garage"])
    }

    func testAPhonePacksANewOrderTheWayItDrawsIt() {
        let phone = ["lock": Cell(column: 0, row: 0), "garage": Cell(column: 2, row: 0), "thermostat": Cell(column: 0, row: 2), "fan": Cell(column: 0, row: 4)]
        let next = plan(phone, "fan", over: Cell(column: 1, row: 0), landing: Cell(column: 1, row: 0), columns: 4, packed: true)
        XCTAssertEqual(next, ["fan": Cell(column: 0, row: 0), "garage": Cell(column: 1, row: 0), "thermostat": Cell(column: 0, row: 2), "lock": Cell(column: 0, row: 4)])
    }
}
