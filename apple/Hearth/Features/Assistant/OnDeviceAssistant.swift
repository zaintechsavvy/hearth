import FoundationModels

/// Ask Hearth on Apple's on-device model, used whenever Apple Intelligence is ready. Its tools act through `HomeStore`,
/// so the server's PIN and guest rules still apply, and they never send an unlock or open: those come back as
/// `confirmations` for the sheet to hold or take the PIN for.
@MainActor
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

    private let store: HomeStore
    private var actions: [AssistantReply.Action] = []
    private var confirmations: [Confirmation] = []
    private lazy var session = makeSession()

    init(store: HomeStore) { self.store = store }

    /// Streams the reply into `partial`; a conversation that outgrows the context window starts over once.
    func ask(_ question: String, partial: (String) -> Void) async throws -> Answer {
        actions = []
        confirmations = []
        var text = ""
        do {
            for try await snapshot in session.streamResponse(to: question) { text = snapshot.content; partial(text) }
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            session = makeSession()
            for try await snapshot in session.streamResponse(to: question) { text = snapshot.content; partial(text) }
        }
        return Answer(text: text, actions: actions, confirmations: confirmations)
    }

    private func makeSession() -> LanguageModelSession {
        let snapshot = store.snapshot
        let rooms = Dictionary(grouping: (snapshot?.devices ?? []).filter { $0.kind != "other" }) { $0.room ?? "No room" }
            .sorted { $0.key < $1.key }
            .map { room, devices in "\(room): \(devices.map { "\($0.name) (\($0.kind))" }.joined(separator: ", "))" }
        let scenes = (snapshot?.scenes ?? []).map(\.name)
        return LanguageModelSession(
            tools: [ControlTool(assistant: self), ThermostatTool(assistant: self), SceneTool(assistant: self), StateTool(assistant: self)],
            instructions: """
            You are Hearth, the assistant for a smart home. Act at once and never ask for permission.
            To change devices, always call controlDevice; to set a temperature, call setThermostat; to run a scene, call runScene.
            To answer what is on, open, locked or how warm it is, always call getHomeState first and never guess.
            Then reply in one short sentence, using only what the tools returned. When a tool says something needs confirming, \
            say it is ready to confirm below.
            Devices by room:
            \(rooms.joined(separator: "\n"))
            Scenes: \(scenes.isEmpty ? "none" : scenes.joined(separator: "; ")).
            """
        )
    }

    // MARK: Tools

    fileprivate func control(_ names: [String], _ action: String, percent: Int?) async -> String {
        let kinds: Set<String> = switch action {
        case "lock", "unlock": ["lock"]
        case "open", "close": ["cover"]
        case "brightness": ["light"]
        default: ["light", "switch", "fan"]
        }
        let devices = names.flatMap { resolve($0, kinds: kinds) }
        guard !devices.isEmpty else { return "No \(kinds.sorted().joined(separator: " or ")) matches \(names.joined(separator: ", "))." }
        var lines: [String] = []
        for device in Set(devices).sorted(by: { $0.name < $1.name }) {
            let command: DeviceCommand? = switch (action, device) {
            case ("on", _), ("off", _): .power(action == "on")
            case ("brightness", .light(let light)) where light.base.available && light.fields.dimmable: percent.map { .brightness(Double(min(100, max(0, $0)))) }
            case ("lock", _), ("unlock", _): .lock(action == "lock")
            case ("open", _), ("close", _): .cover(action)
            default: nil
            }
            guard let command else { lines.append("\(device.name) cannot do that."); continue }
            lines.append(await send(device, command))
        }
        return lines.joined(separator: " ")
    }

    fileprivate func thermostat(_ name: String?, _ temperature: Double) async -> String {
        guard let device = resolve(name ?? "", kinds: ["thermostat"]).first ?? store.snapshot?.devices.first(where: { $0.kind == "thermostat" }) else { return "There is no thermostat." }
        return await send(device, .targetTemperature(temperature))
    }

    fileprivate func scene(_ name: String) async -> String {
        let folded = Search.terms(name)
        guard let scene = store.snapshot?.scenes.first(where: { Search.terms($0.name) == folded })
            ?? store.snapshot?.scenes.first(where: { scene in folded.contains { Search.terms(scene.name).contains($0) } })
        else { return "There is no scene called \(name)." }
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
        let devices = (store.snapshot?.devices ?? []).filter { $0.kind != "other" }
        let matched = filter.map { resolve($0, kinds: nil) } ?? []
        return (matched.isEmpty ? devices : matched).map { "\($0.name)\($0.room.map { " (\($0))" } ?? ""): \($0.state.text)" }.joined(separator: "\n")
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
    private func resolve(_ name: String, kinds: Set<String>?) -> [Device] {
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
    let description = "Turns devices on or off, sets a light's brightness, locks or unlocks, and opens or closes doors, garages and blinds."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "Exact device names from the list, or only a room name, such as Kitchen, to act on every matching device in that room")
        var devices: [String]
        @Guide(.anyOf(["on", "off", "brightness", "lock", "unlock", "open", "close"]))
        var action: String
        @Guide(description: "Brightness from 0 to 100, only for the brightness action")
        var percent: Int?
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.control(arguments.devices, arguments.action, percent: arguments.percent)
    }
}

private struct ThermostatTool: Tool {
    let name = "setThermostat"
    let description = "Sets a thermostat's target temperature, in the thermostat's own unit."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "The thermostat's name, if the home has more than one")
        var thermostat: String?
        var temperature: Double
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.thermostat(arguments.thermostat, arguments.temperature)
    }
}

private struct SceneTool: Tool {
    let name = "runScene"
    let description = "Runs one of the home's scenes."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "The scene's name as listed")
        var scene: String
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.scene(arguments.scene)
    }
}

private struct StateTool: Tool {
    let name = "getHomeState"
    let description = "Returns what each device is doing now: on or off, open or closed, locked, temperatures and readings."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "A device name, room or kind to narrow the answer, or nothing for the whole home")
        var filter: String?
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.state(arguments.filter)
    }
}
