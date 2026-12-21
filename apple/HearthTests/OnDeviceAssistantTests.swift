import XCTest
@testable import Hearth

/// Ask Hearth's answers without the model, in the demo home.
@MainActor
final class OnDeviceAssistantTests: XCTestCase {
    private var store: HomeStore!
    private var assistant: OnDeviceAssistant!

    override func setUp() async throws {
        store = HomeStore(backend: .demo(DemoHome()))
        assistant = OnDeviceAssistant(store: store)
    }

    private func ask(_ question: String) async -> String? { await assistant.quick(question)?.text }

    private var music: Player? { if case .mediaPlayer(let player) = store.snapshot?.device("demo:music") { player } else { nil } }

    func testPausingResumingAndSkippingTheMusic() async throws {
        let pause = await ask("Pause the music")
        XCTAssertEqual(pause, "Paused the music.")
        XCTAssertEqual(music?.state, "paused")
        let resume = await ask("Resume")
        XCTAssertEqual(resume, "Playing Me + You by The Kid LAROI.")
        XCTAssertEqual(music?.playing, true)
        let skip = await assistant.quick("Next song")
        XCTAssertEqual(skip?.actions.first?.ok, true)
        let louder = await ask("turn it up")
        XCTAssertEqual(louder, "The music is at 45% volume.")
    }

    func testWhatsPlayingAndWhatsOn() async {
        let playing = await ask("What's playing?")
        XCTAssertEqual(playing, "Me + You by The Kid LAROI is playing.")
        let garage = await ask("Is the garage open?")
        XCTAssertEqual(garage, "No, the garage door is closed.")
        let doors = await ask("Any doors open?")
        XCTAssertEqual(doors, "No, none are open.")
        let on = await ask("Is anything on?")
        XCTAssertTrue(on?.hasSuffix("are on.") == true, on ?? "")
    }

    func testAskingWhichOneThenActingOnTheAnswer() async {
        let question = await ask("Turn off the lamp")
        XCTAssertEqual(question, "Which one, Floor lamp, Bedside lamp or Night lamp?")
        let done = await ask("the floor one")
        XCTAssertEqual(done, "Done.")
        XCTAssertEqual(store.snapshot?.device("demo:living-lamp")?.isOn, false)
        let back = await ask("Turn it back on")
        XCTAssertEqual(back, "Done.")
        XCTAssertEqual(store.snapshot?.device("demo:living-lamp")?.isOn, true)
    }

    func testPickOneActsOnTheFirst() async {
        let question = await ask("Turn on the chandelier")
        XCTAssertTrue(question?.hasPrefix("Which one, ") == true, question ?? "")
        let done = await ask("pick one")
        XCTAssertEqual(done, "Done.")
    }

    func testANewRequestInsteadOfAnAnswerIsCarriedOut() async {
        _ = await ask("Turn off the lamp")
        let done = await ask("Turn off the porch light")
        XCTAssertEqual(done, "Done.")
        XCTAssertEqual(store.snapshot?.device("demo:living-lamp")?.isOn, true)
    }

    func testDevicesSharingANameAreAskedAboutByRoom() async throws {
        try await store.rename("demo:office-plug", to: "Bedside lamp")
        let question = await ask("Turn on the bedside lamp")
        XCTAssertEqual(question, "Which one, Bedside lamp in the bedroom or Bedside lamp in the office?")
        _ = await ask("the office")
        XCTAssertEqual(store.snapshot?.device("demo:office-plug")?.isOn, true)
        XCTAssertEqual(store.snapshot?.device("demo:bedside")?.isOn, false)
    }

    func testFollowUpsAfterAQuestionMeanWhatItFound() async {
        _ = await ask("Which lights are on?")
        _ = await ask("Turn them off")
        XCTAssertEqual(store.snapshot?.device("demo:kitchen-pendants")?.isOn, false)
        XCTAssertEqual(store.snapshot?.device("demo:porch")?.isOn, false)
        let still = await ask("Is anything still on?")
        XCTAssertFalse(still?.contains("Pendants") ?? true, still ?? "")
    }

    func testNudgingAThermostat() async {
        let lower = await ask("Lower the bedroom thermostat by two degrees")
        XCTAssertEqual(lower, "The bedroom is now set to 19°.")
    }

    func testASceneIsRunOnlyByItsWholeName() async {
        let movie = await ask("Run movie night")
        XCTAssertNil(movie)
        let night = await assistant.quick("Run good night")
        XCTAssertEqual(night?.actions.map(\.name), ["Good night"])
    }

    func testTheTilesNameIsUsed() async {
        let done = await assistant.quick("Turn off the standing fan")
        XCTAssertEqual(done?.actions.first?.name, "Standing fan")
        XCTAssertEqual(store.snapshot?.device("demo:bedroom-fan")?.isOn, false)
    }
}
