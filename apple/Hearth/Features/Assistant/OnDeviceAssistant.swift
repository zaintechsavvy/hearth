import Foundation
import FoundationModels

/// Ask Hearth's plain commands, and Apple's on-device model for the rest whenever Apple Intelligence is ready. Its tools act through `HomeStore`,
/// so the server's PIN and guest rules still apply, and they never send an unlock or open: those come back as
/// `confirmations` for the sheet to hold or take the PIN for.
@MainActor @Observable
final class OnDeviceAssistant {
    struct Confirmation: Hashable {
        let device: Device
        let command: DeviceCommand
    }

    struct Answer {
        var text: String
        var actions: [AssistantReply.Action]
        var confirmations: [Confirmation]
    }

    static var available: Bool { SystemLanguageModel.default.isAvailable }

    static let listed: Set<String> = ["light", "switch", "fan", "thermostat", "lock", "cover", "binary_sensor", "sensor"]

    /// What it is doing for the question in flight, such as "Turning off the fan…", once it knows.
    private(set) var doing: String?

    @ObservationIgnored let store: HomeStore
    @ObservationIgnored private var actions: [AssistantReply.Action] = []
    @ObservationIgnored private var confirmations: [Confirmation] = []
    @ObservationIgnored private var session: LanguageModelSession?

    init(store: HomeStore) { self.store = store }

    /// Loads the model and its instructions for the next question while the person is still typing or speaking.
    func prewarm() {
        let next = makeSession()
        next.prewarm()
        session = next
    }

    /// Answers a plain command or small talk at once, otherwise streams the model's reply into `partial`, or returns nil
    /// without the model. Each question gets a fresh session, so no earlier reply leaks into the next answer.
    func ask(_ question: String, partial: (String) -> Void) async throws -> Answer? {
        actions = []
        confirmations = []
        doing = nil
        if let text = await command(question) { return Answer(text: text, actions: actions, confirmations: confirmations) }
        guard Self.available else { return nil }
        let session = session ?? makeSession()
        defer { prewarm() }
        var text = ""
        for try await snapshot in session.streamResponse(to: question) { text = snapshot.content; partial(text) }
        return Answer(text: text, actions: actions, confirmations: confirmations)
    }

    private func makeSession() -> LanguageModelSession {
        let snapshot = store.snapshot
        let rooms = Dictionary(grouping: (snapshot?.devices ?? []).filter { Self.listed.contains($0.kind) }) { $0.room ?? "No room" }
            .sorted { $0.key < $1.key }
            .map { room, devices in "\(room): \(devices.map(\.name).joined(separator: ", "))" }
        let scenes = (snapshot?.scenes ?? []).map(\.name)
        return LanguageModelSession(
            tools: [ControlTool(assistant: self), SceneTool(assistant: self), StateTool(assistant: self)],
            instructions: """
            You are Hearth, a smart home assistant. Act at once; never ask permission. Change devices with controlDevice, \
            run scenes with runScene, and call getHomeState, filtered to what the question is about, before saying what \
            anything is doing. Answer only what was asked, in one short sentence from what the tools return, and never \
            mention other devices. If a tool says to confirm, say it is ready to confirm below.
            Devices by room:
            \(rooms.joined(separator: "\n"))
            Scenes: \(scenes.isEmpty ? "none" : scenes.joined(separator: ", "))
            """
        )
    }

    // MARK: Commands without the model

    /// "Turn off the kitchen lights", "lock the front door", "dim the lamp to 30%", "set the bedroom to 21", "run good
    /// night", "is the front door locked": when the words name something in the home, it acts or answers without a
    /// round trip to the model.
    private func command(_ question: String) async -> String? {
        let words = Search.terms(String(question.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "%" ? $0 : " " }))
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { !$0.isEmpty }
        let filler: Set<String> = ["please", "can", "could", "you", "hey", "hearth"]
        let line = words.drop { filler.contains($0) }.reversed().drop { $0 == "please" }.reversed().joined(separator: " ")
        if let reply = Self.smallTalk(line) { return reply }
        if let answer = answer(Array(words.drop { filler.contains($0) })) { return answer }
        var lines: [String]?
        if let match = line.wholeMatch(of: /(?:turn|switch) (on|off) (.+)/) {
            lines = await run(String(match.2), String(match.1), value: nil)
        } else if let match = line.wholeMatch(of: /(?:turn|switch) (.+) (on|off)/) {
            lines = await run(String(match.1), String(match.2), value: nil)
        } else if let match = line.wholeMatch(of: /(lock|unlock|open|close) (.+)/) {
            lines = await run(String(match.2), String(match.1), value: nil)
        } else if let match = line.wholeMatch(of: /(set|dim|brighten) (.+) to (\d+(?:\.\d+)?)( ?%| percent| degrees)?/), let value = Double(match.3) {
            if match.1 == "set", match.4.map({ $0.contains("degrees") }) ?? true { lines = await run(String(match.2), "temperature", value: value) }
            if lines == nil, match.4.map({ !$0.contains("degrees") }) ?? true { lines = await run(String(match.2), "brightness", value: value) }
        } else if let match = line.wholeMatch(of: /(?:run|start|activate) (.+?)(?: scene)?/), scene(named: String(match.1)) != nil {
            lines = [await scene(String(match.1))]
        } else if let scene = scene(named: line), Search.terms(scene.name) == words {
            lines = [await self.scene(line)]
        }
        guard let lines else { return nil }
        if !confirmations.isEmpty { return "Ready to confirm below." }
        return actions.count == lines.count && actions.allSatisfy(\.ok) ? "Done." : lines.joined(separator: " ")
    }

    private static func smallTalk(_ line: String) -> String? {
        if line.isEmpty || line.wholeMatch(of: /(?:hi|hello|hey|yo|good (?:morning|afternoon|evening))(?: there)?/) != nil { return "Hi. What can I do?" }
        if line.wholeMatch(of: /(?:thank you|thank u|thanks|thx|ty|cheers|ta)(?: (?:so much|very much|a lot|again|hearth))*/) != nil { return "You're welcome." }
        if line.wholeMatch(of: /(?:ok|okay|k|great|perfect|nice|cool|awesome|good|got it|sounds good|never ?mind|that s all|that s it)(?: thanks| thank you)?/) != nil { return "Okay." }
        return nil
    }

    private func run(_ target: String, _ action: String, value: Double?) async -> [String]? {
        let name = Self.bare(target)
        let devices = resolve(name, kinds: Self.kinds(action))
        guard !devices.isEmpty else { return nil }
        doing = Self.doing(action, name, value: value)
        return await apply(devices, action, value: value)
    }

    private static func bare(_ target: String) -> String {
        target.replacing(/^(?:all |every )?(?:the |my |our )/, with: "")
    }

    private static func doing(_ action: String, _ target: String, value: Double?) -> String {
        let target = "the \(bare(target.lowercased()))"
        return switch (action, value) {
        case ("brightness", let value?): "Setting \(target) to \(Int(value.rounded()))%…"
        case ("temperature", let value?): "Setting \(target) to \(Temperature.format(value))°…"
        case ("on", _), ("off", _): "Turning \(action) \(target)…"
        case ("lock", _), ("unlock", _), ("open", _), ("close", _): "\(action == "close" ? "Closing" : action == "open" ? "Opening" : action.capitalized + "ing") \(target)…"
        default: "Changing \(target)…"
        }
    }

    // MARK: Tools

    private static func kinds(_ action: String) -> Set<String> {
        switch action {
        case "lock", "unlock": ["lock"]
        case "open", "close": ["cover"]
        case "brightness": ["light"]
        case "temperature": ["thermostat"]
        default: ["light", "switch", "fan"]
        }
    }

    fileprivate func control(_ names: [String], _ action: String, value: Double?) async -> String {
        doing = Self.doing(action, ListFormatter.localizedString(byJoining: names), value: value)
        let kinds = Self.kinds(action)
        var devices = names.flatMap { resolve($0, kinds: kinds) }
        if devices.isEmpty, action == "temperature", let thermostat = store.snapshot?.devices.first(where: { $0.kind == "thermostat" }) { devices = [thermostat] }
        guard !devices.isEmpty else { return "No \(kinds.sorted().joined(separator: " or ")) matches \(names.joined(separator: ", "))." }
        return await apply(devices, action, value: value).joined(separator: " ")
    }

    private func apply(_ devices: [Device], _ action: String, value: Double?) async -> [String] {
        var lines: [String] = []
        for device in Set(devices).sorted(by: { $0.name < $1.name }) {
            let command: DeviceCommand? = switch (action, device) {
            case ("on", _), ("off", _): .power(action == "on")
            case ("brightness", .light(let light)) where light.base.available && light.fields.dimmable: value.map { .brightness(min(100, max(0, $0))) }
            case ("temperature", _): value.map { .targetTemperature($0) }
            case ("lock", _), ("unlock", _): .lock(action == "lock")
            case ("open", _), ("close", _): .cover(action)
            default: nil
            }
            guard let command else { lines.append("\(device.name) cannot do that."); continue }
            lines.append(await send(device, command))
        }
        return lines
    }

    private func scene(named name: String) -> HearthScene? {
        let folded = Search.terms(name)
        return store.snapshot?.scenes.first(where: { Search.terms($0.name) == folded })
            ?? store.snapshot?.scenes.first(where: { scene in folded.contains { Search.terms(scene.name).contains($0) } })
    }

    fileprivate func scene(_ name: String) async -> String {
        guard let scene = scene(named: name) else { return "There is no scene called \(name)." }
        doing = "Running \(scene.name)…"
        do {
            let run = try await store.run(scene)
            let ok = run.failed.isEmpty
            actions.append(.init(deviceId: scene.id, name: scene.name, summary: ok ? "Ran" : "\(run.failed.count) failed", ok: ok))
            return ok ? "Ran \(scene.name)." : "Ran \(scene.name), but \(run.failed.map(\.name).joined(separator: ", ")) failed."
        } catch {
            actions.append(.init(deviceId: scene.id, name: scene.name, summary: "Failed", ok: false))
            return "\(scene.name) failed: \(error.localizedDescription)"
        }
    }

    fileprivate func state(_ filter: String?) -> String {
        doing = filter.map { "Checking the \(Self.bare($0.lowercased()))…" } ?? "Checking the home…"
        let devices = relevant(filter)
        guard !devices.isEmpty else { return "Nothing in the home matches \(filter ?? "that")." }
        return devices.map(Self.reading).joined(separator: "\n")
    }

    private func send(_ device: Device, _ command: DeviceCommand) async -> String {
        if device.isSensitive(command) {
            confirmations.append(Confirmation(device: device, command: command))
            return "Not done: \(command.actionWord.lowercased()) \(device.name) needs the person to confirm with the button below."
        }
        do {
            try await store.send(device, command)
            let done = store.snapshot?.device(device.id) ?? device.applying(command)
            actions.append(.init(deviceId: device.id, name: device.name, summary: done.state.text, ok: true))
            return "\(device.name) is now \(done.state.text)."
        } catch {
            actions.append(.init(deviceId: device.id, name: device.name, summary: "Failed", ok: false))
            return "\(device.name) failed: \(error.localizedDescription)"
        }
    }

    /// A device by its name, every device in a named room, or every device of a kind ("lights"), narrowed to `kinds`.
    func resolve(_ name: String, kinds: Set<String>?) -> [Device] {
        let devices = (store.snapshot?.devices ?? []).filter { kinds?.contains($0.kind) ?? true }
        let terms = Search.terms(name)
        guard !terms.isEmpty else { return [] }
        if let exact = devices.first(where: { Search.terms($0.name) == terms }) { return [exact] }
        let room = devices.filter { Search.terms($0.room ?? "") == terms }
        if !room.isEmpty { return room }
        let mentioned = devices.filter { device in terms.contains { $0.hasPrefix(device.kind) } }
        let words = terms.filter { term in !["the", "all", "every"].contains(term) && !devices.contains { term.hasPrefix($0.kind) } }
        guard !words.isEmpty else { return mentioned }
        return (mentioned.isEmpty ? devices : mentioned).filter { device in words.allSatisfy((Search.terms(device.name) + Search.terms(device.room ?? "")).contains) }
    }
}

private struct ControlTool: Tool {
    let name = "controlDevice"
    let description = "Switches, dims, locks, opens or closes devices, or sets a thermostat."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "Device names from the list, or a room name for every match in it")
        var devices: [String]
        @Guide(.anyOf(["on", "off", "brightness", "temperature", "lock", "unlock", "open", "close"]))
        var action: String
        @Guide(description: "Brightness 0 to 100, or the target temperature")
        var value: Double?
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.control(arguments.devices, arguments.action, value: arguments.value)
    }
}

private struct SceneTool: Tool {
    let name = "runScene"
    let description = "Runs a scene."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "The scene's name")
        var scene: String
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.scene(arguments.scene)
    }
}

private struct StateTool: Tool {
    let name = "getHomeState"
    let description = "Says what the devices a question is about are doing now."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "What the question is about: a device, a room, or a kind such as temperature, lights, locks or doors")
        var filter: String?
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.state(arguments.filter)
    }
}
