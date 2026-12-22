import XCTest
@testable import Hearth

@MainActor
final class MediaRequestTests: XCTestCase {
    private func parse(_ line: String) -> MediaRequest? { MediaRequest.parse(line) }

    func testPlaybackRequests() {
        XCTAssertEqual(parse("pause the music"), MediaRequest(action: .pause))
        XCTAssertEqual(parse("pause music"), MediaRequest(action: .pause))
        XCTAssertEqual(parse("stop the music in the kitchen"), MediaRequest(action: .pause, target: "kitchen"))
        XCTAssertEqual(parse("resume"), MediaRequest(action: .play))
        XCTAssertEqual(parse("play the music"), MediaRequest(action: .play))
        XCTAssertEqual(parse("turn off the music"), MediaRequest(action: .pause))
        XCTAssertEqual(parse("turn the music back on"), MediaRequest(action: .play))
    }

    func testSkipping() {
        XCTAssertEqual(parse("next song"), MediaRequest(action: .next))
        XCTAssertEqual(parse("skip this song"), MediaRequest(action: .next))
        XCTAssertEqual(parse("skip"), MediaRequest(action: .next))
        XCTAssertEqual(parse("play the previous song"), MediaRequest(action: .previous))
        XCTAssertEqual(parse("go back a song"), MediaRequest(action: .previous))
    }

    func testVolume() {
        XCTAssertEqual(parse("turn it up"), MediaRequest(action: .louder))
        XCTAssertEqual(parse("turn the volume down"), MediaRequest(action: .quieter))
        XCTAssertEqual(parse("turn down the music"), MediaRequest(action: .quieter))
        XCTAssertEqual(parse("louder"), MediaRequest(action: .louder))
        XCTAssertEqual(parse("make it quieter"), MediaRequest(action: .quieter))
        XCTAssertEqual(parse("set the volume to 30"), MediaRequest(action: .volume, value: 30))
        XCTAssertEqual(parse("set the kitchen speaker volume to 20 percent"), MediaRequest(action: .volume, target: "kitchen speaker", value: 20))
        XCTAssertEqual(parse("mute"), MediaRequest(action: .mute))
    }

    func testOtherRequestsAreNotMusic() {
        XCTAssertNil(parse("turn off the lights"))
        XCTAssertNil(parse("open the garage"))
        XCTAssertNil(parse("set the bedroom to 21"))
        XCTAssertNil(parse("turn the lights down"))
    }
}
