import XCTest
@testable import Hearth

@MainActor
final class HomeKitPrivacyTests: XCTestCase {
    let privateID = "homekit:private:service?name=Hall&room=Upstairs"
    let fields = ["home":"House","room":"Hall","name":"North fixture","service":"Bulb","type":"43"]
    let legacy = "homekit:AA:BB?name=North%20fixture&room=Hall&home=House&service=Bulb&type=43&maker=Acme&model=X"
    func testSharedLayoutAndVisibilityRoundTrip() throws {
        let camera = SavedTile(id:"A", kind:"camera",link:"homekit:ABC?home=House&room=Hall&name=Garden",size:TileSize(2,2))
        let plain = SavedTile(id:"B", kind:"light",link:"ha:b",size:TileSize(1,1))
        let lamp = SavedTile(id:"C", kind:"light",link:legacy,size:TileSize(1,1),when:TileWhen(device:.init(id:legacy,state:"on")))
        let input = [camera,plain,lamp]
        let saved = try SharedAppleLink.layout(input,stored:[],source:nil)
        XCTAssertEqual(saved.map(\.id),input.map(\.id))
        XCTAssertEqual(saved[1],plain)
        XCTAssertEqual(SharedAppleLink(saved[0].link)?.kind,.camera)
        XCTAssertTrue(SharedAppleLink(saved[2].link)?.matches(fields) == true)
        XCTAssertTrue(SharedAppleLink(saved[2].when?.device?.id)?.matches(fields) == true)
        XCTAssertEqual(try SharedAppleLink.layout(input,stored:saved,source:nil),saved)
        let json: JSONValue = ["pageId":"home","tiles":JSONValue(saved)]
        let data = try JSONEncoder().encode(json)
        let body = String(decoding:data,as:UTF8.self)
        for raw in ["homekit:ABC","AA:BB","Garden","fixture","Hall","House","Acme","maker=","model="] {
            XCTAssertFalse(body.contains(raw))
        }
        let api = APIClient(server:URL(string:"https://example.invalid/prefix")!,token:nil)
        XCTAssertNoThrow(try APIClient.checkDeviceBoundary(api.request("/api/v1/layout",method:"PUT",body:data)))
        XCTAssertThrowsError(try APIClient.checkDeviceBoundary(api.request("/api/v1/layout",method:"POST",body:data)))
    }

    func testDifferentLocalIDsAndAmbiguousDevices() throws {
        let key = try XCTUnwrap(SharedAppleLink(SharedAppleLink.portable(legacy)))
        var other = fields
        other["room"] = "Garage"
        let candidates = ["id-on-ipad":fields,"other":other]
        XCTAssertEqual(key.unique(candidates,fields: { $0.value })?.key,"id-on-ipad")
        XCTAssertNil(key.unique([fields,fields],fields:{ $0 }))
        XCTAssertNil(key.unique([other],fields:{ $0 }))
        XCTAssertNotEqual(try SharedAppleLink.portable(legacy),key.string)
        XCTAssertThrowsError(try SharedAppleLink.portable("homekit:raw-id"))
        XCTAssertNil(SharedAppleLink(key.string + "?name=Hall"))
    }

    func testOnlyConfigurationFieldsAllowed() throws {
        let link = try SharedAppleLink.portable(legacy)
        let action = SceneAction(deviceId:link,command:.power(true))
        let input = SceneInput(name:"Evening",actions:[action,SceneAction(deviceId:"ha:bulb",command:.power(false))])
        let api = APIClient(server:URL(string:"https://example.invalid")!,token:nil)
        let create = try JSONEncoder().encode(["args":[JSONValue(input)]])
        let update = try JSONEncoder().encode(["args":[JSONValue.string("existing"),JSONValue(input)]])
        for (action,body) in [("createScene",create),("updateScene",update)] {
            XCTAssertNoThrow(try APIClient.checkDeviceBoundary(api.request("/api/v1/actions/" + action,method:"POST",body:body)))
            XCTAssertThrowsError(try APIClient.checkDeviceBoundary(api.request("/api/v1/actions/saveAutomation",method:"POST",body:body)))
        }
        let nested: JSONValue = ["tiles":[["options":["source":.string(link)]]]]
        let data = try JSONEncoder().encode(nested)
        XCTAssertThrowsError(try APIClient.checkDeviceBoundary(api.request("/api/v1/layout",method:"PUT",body:data)))
        let raw: JSONValue = ["tiles":[["link":.string(legacy)]]]
        XCTAssertThrowsError(try APIClient.checkDeviceBoundary(api.request("/api/v1/layout",method:"PUT",body:try JSONEncoder().encode(raw))))
    }

    func testLegacyOverlayDoesNotHideNewSharedTiles() {
        let old = SavedTile(id:"one",kind:"light",link:legacy,size:TileSize(1,1))
        let second = SavedTile(id:"two",kind:"camera",link:"homekit:second",size:TileSize(2,2))
        var local = LocalAppleHome()
        local.pages["home"] = [.init(index:0,tile:old)]
        let result = local.merged([second],page:"home")
        XCTAssertEqual(result,[old,second])
        XCTAssertEqual(local.pendingLayout(result,page:"home"),[old,second])
        XCTAssertNil(local.pages["home"])
    }

    func testFilterRequestsBeforeRouting() throws {
        let api = APIClient(server:URL(string:"https://example.invalid")!,token:nil)
        for path in ["/api/v1/homekit/cameras/some-id/snapshot","/api/v1/activity/apple-home","/api/devices/homekit%3Aopaque"] {
            XCTAssertThrowsError(try APIClient.checkDeviceBoundary(api.request(path)))
        }
        let body = try JSONEncoder().encode(["args": ["devices":[privateID]]])
        XCTAssertThrowsError(try APIClient.checkDeviceBoundary(api.request("/api/v1/actions/createScene",method:"POST",body:body)))
        XCTAssertNoThrow(try APIClient.checkDeviceBoundary(api.request("/api/v1/layout",method:"PUT",body:Data(#"{"pageId":"home","tiles":[]}"#.utf8))))
    }

    func testAccountScopeAndProtection() throws {
        XCTAssertNotEqual(LocalAppleHome.file(scope:"a"), LocalAppleHome.file(scope:"b"))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("local.json")
        try LocalAppleHome().write(to:url)
        XCTAssertTrue(try dir.resourceValues(forKeys:[.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    func testMixedSceneAndItsTileStayOutOfTheSharedCache() throws {
        let action = SceneAction(deviceId: privateID, command: .power(true))
        let scene = HearthScene(id: "homekit:scene:A", name: "Private scene", actions: [action])
        var state = LocalAppleHome()
        state.scenes = [scene]
        let sceneTile = SavedTile(id: "private-scene", kind: "scene", link: "scene:" + scene.id, size: TileSize(1,1))
        let shared = state.pendingLayout([sceneTile], page: "home")
        XCTAssertTrue(shared.isEmpty)
        var server = DemoHome().snapshot.withoutHomeKit
        server.pages = [DashboardPage(id:"home", name:"Home", layout:shared)]
        let merged = state.applying(to: server)
        XCTAssertTrue(merged.scenes.contains(scene))
        XCTAssertEqual(merged.pages[0].layout, [sceneTile])
        XCTAssertEqual(merged.withoutHomeKit, server)
    }

    func testLegacyEndpointsAreRejectedBeforeRouteSelection() async {
        let api = APIClient(server: URL(string:"https://example.invalid")!,token:nil)
        do {
            _ = try await api.routed(api.request("/api/v1/activity/apple-home",method:"POST"))
            XCTFail("An Apple Home route reached network selection")
        } catch let error as APIError { XCTAssertEqual(error.message,"Hearth can’t send this Apple Home information.") }
        catch { XCTFail("Unexpected routing error: \(error)") }
    }

    func testSharedMixedSceneUpdatesInPlaceAndRefusesUnlock() async throws {
        let home = DemoHome()
        let store = HomeStore(backend: .demo(home))
        let link = try SharedAppleLink.portable(legacy)
        var input = SceneInput(name: "Evening", actions: [
            SceneAction(deviceId: "demo:side-light", command: .power(false)),
            SceneAction(deviceId: link, command: .power(true))
        ])
        let created = try await store.saveScene(input, existing: nil)
        let id = try XCTUnwrap(created)
        input.name = "Good evening"
        let edited = try await store.saveScene(input, existing: id)
        XCTAssertEqual(edited, id)
        XCTAssertEqual(home.snapshot.scenes.filter { $0.id == id }.map(\.actions), [input.actions])
        input.actions[1].command = .lock(false)
        do {
            _ = try await store.saveScene(input, existing: id)
            XCTFail("Allowed an unlock in a scene")
        } catch let error as APIError { XCTAssertEqual(error.status, 400) }
        XCTAssertEqual(home.snapshot.scenes.first { $0.id == id }?.actions[1].command, .power(true))
    }
}
