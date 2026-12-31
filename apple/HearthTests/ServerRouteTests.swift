import XCTest
import Synchronization
@testable import Hearth

final class ServerRouteTests: XCTestCase, @unchecked Sendable {
    private let home = URL(string: "http://hearth.local:3000")!
    private let away = URL(string: "http://test.example.ts.net:3000")!

    func testReconnectKeepsOptionalAwayOnlyForTheSameHouse() {
        let saved = SavedRoute(home: home, away: away, discovered: false)
        let other = URL(string: "https://another.example.invalid")!
        XCTAssertEqual(saved.connecting(to: home, optionalAway: nil), saved)
        XCTAssertNil(saved.connecting(to: other, optionalAway: nil).away)
        XCTAssertEqual(saved.connecting(to: home, optionalAway: other).away, other)
    }

    func testSwitchAndReturn() async throws {
        let home = home
        for problem in [HearthProbe.dns, .wrongService, .timeout, .refused, .offline, .unreachable] {
            let route = try await ServerRoute.choose(home: home, away: away) { url, _ in url == home ? problem : .ready }
            XCTAssertEqual(route, away)
        }
        let preferred = try await ServerRoute.choose(home: home, away: away) { _, _ in .ready }
        XCTAssertEqual(preferred, home)
    }

    func testFailClosedAndRecover() async throws {
        do {
            _ = try await ServerRoute.choose(home: home, away: away) { _, _ in .wrongService }
            XCTFail("Neither endpoint is Hearth")
        } catch ServerProblem.unreachable {}
        let result = try await ServerRoute.choose(home: home, away: away, excluding: home) { _, _ in .ready }
        XCTAssertEqual(result, away)
        let back = try await ServerRoute.choose(home: home, away: away, excluding: away) { _, _ in .ready }
        XCTAssertEqual(back, home)
    }

    func testManifestAndStatus() {
        func probe(_ name: String, _ status: Int, url: URL? = nil) -> HearthProbe {
            HearthProbe.inspect(Data("{\"name\":\"\(name)\"}".utf8),
                                HTTPURLResponse(url: url ?? home, statusCode: status, httpVersion: nil, headerFields: nil)!, expected: home)
        }
        XCTAssertEqual(probe("Hearth", 200), .ready)
        XCTAssertEqual(probe("Home Assistant", 200), .wrongService)
        XCTAssertEqual(probe("Hearth", 404), .wrongService)
        XCTAssertEqual(probe("Hearth", 503), .unreachable)
        XCTAssertEqual(probe("Hearth", 200, url: away), .wrongService)
        XCTAssertEqual(HearthProbe.classify(.cannotFindHost), .dns)
        XCTAssertEqual(HearthProbe.classify(.serverCertificateUntrusted), .certificate)
        XCTAssertEqual(HearthProbe.classify(.timedOut), .timeout)
    }

    func testExplicitPortAndScheme() {
        XCTAssertEqual(APIClient.normalize("test.example.ts.net:3000"), away)
        XCTAssertNil(APIClient.normalize("file:///tmp/a"))
        XCTAssertNil(APIClient.normalize("http://user:password@example.com"))
    }

    func testPrivateNetworkHints() {
        XCTAssertTrue(HearthProbe.usesTailscale(away))
        XCTAssertTrue(HearthProbe.usesTailscale(URL(string: "http://100.64.1.2:3000")))
        XCTAssertFalse(HearthProbe.usesTailscale(URL(string: "https://100.128.1.2")))
        XCTAssertFalse(HearthProbe.usesTailscale(URL(string: "https://a.ts.net.example.com")))
        XCTAssertFalse(HearthProbe.usesTailscale(home))
    }

    func testNoDuplicateRoutes() async {
        do {
            _ = try await ServerRoute.choose(home: home, away: home, excluding: home) { _, _ in
                XCTFail("Retried a failed endpoint")
                return .ready
            }
            XCTFail("Expected an outage")
        } catch ServerProblem.unreachable {} catch { XCTFail(error.localizedDescription) }
    }

    func testBadHomeWithoutAlternate() async {
        do {
            _ = try await ServerRoute.choose(home: home, away: nil) { _, _ in .wrongService }
            XCTFail("Unexpected success")
        } catch ServerProblem.notHearth {} catch { XCTFail(error.localizedDescription) }
    }

    func testPathChangeDuringFailedProbeAndReturnHome() async throws {
        let home = home, away = away
        let connected = Mutex(false)
        let atHome = Mutex(false)
        let reference = Mutex<ServerRoute?>(nil)
        let router = ServerRoute(readAway: { away }) { url, _ in
            if url == home { return atHome.withLock { $0 } ? .ready : .wrongService }
            let alreadyConnected = connected.withLock { active in
                defer { active = true }
                return active
            }
            if !alreadyConnected {
                reference.withLock { $0 }?.forget()
                return .dns
            }
            return .ready
        }
        reference.withLock { $0 = router }
        defer { reference.withLock { $0 = nil } }
        let result = try await router.resolve(home)
        XCTAssertEqual(result, away)
        XCTAssertEqual(router.base(for: home), away)
        atHome.withLock { $0 = true }
        router.forget()
        let restored = try await router.resolve(home)
        XCTAssertEqual(restored, home)
    }

    func testOfflineResultIsNeverCached() async throws {
        let home = home, away = away
        let working = Mutex(false)
        let router = ServerRoute(readAway: { away }) { url, _ in
            url == away && working.withLock { $0 } ? .ready : .timeout
        }
        do {
            _ = try await router.resolve(home)
            XCTFail("Offline devices should keep their session and wait for a route")
        } catch ServerProblem.unreachable {}
        working.withLock { $0 = true }
        let result = try await router.resolve(home)
        XCTAssertEqual(result, away)
    }
}
