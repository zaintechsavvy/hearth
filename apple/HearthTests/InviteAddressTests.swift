import XCTest
@testable import Hearth

final class InviteAddressTests: XCTestCase {
    func testTheAwayAddressWinsOverTheServer() {
        let address = InviteAddress(server: "http://10.0.0.83:3000", away: "https://hearth.example.com/")
        XCTAssertEqual(address.base, "https://hearth.example.com")
        XCTAssertNil(address.note)
    }

    func testAPrivateServerWithNoAwayAddressWorksOnlyAtHome() {
        for server in ["http://10.0.0.83:3000", "http://192.168.1.4:3000", "http://172.20.0.2", "http://homeassistant.local:3000", "http://hearth:3000", "http://[fd12::1]:3000"] {
            XCTAssertEqual(InviteAddress(server: server, away: "").note?.title, "Only works on your home network", server)
        }
    }

    func testATailscaleAddressReachesOnlyTheTailnet() {
        XCTAssertEqual(InviteAddress(server: "http://10.0.0.83:3000", away: "https://hearth.tail0000.ts.net").note?.title, "Only for people on your tailnet")
        XCTAssertEqual(InviteAddress(server: "http://100.101.102.103:3000", away: "").note?.title, "Only for people on your tailnet")
    }

    func testPublicAddressesNeedNoNote() {
        XCTAssertNil(InviteAddress(server: "http://172.32.0.1:3000", away: "").note)
        XCTAssertNil(InviteAddress(server: "https://abc123.ui.nabu.casa", away: "").note)
    }
}
