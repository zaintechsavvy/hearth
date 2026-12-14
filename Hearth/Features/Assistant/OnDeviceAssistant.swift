import Foundation
import FoundationModels

/// Ask Hearth's plain commands, and Apple's on-device model for the rest whenever Apple Intelligence is ready. Its tools act through `HomeStore`,
/// so the server's PIN and guest rules still apply, and an unlock or open comes back as a `confirmation` for the sheet
/// to hold or take the PIN for, unless the person turned that off and no PIN is needed.
@MainActor @Observable
final class OnDeviceAssistant {
    struct Confirmation: Hashable {
        let device: Device
        let command: DeviceCommand
    }

    private struct Offer {
        let device: Device
        let action: String
        let value: Double?
    }

    struct Answer {
        var text: String
        var actions: [AssistantReply.Action]
        var confirmations: [Confirmation]
    }

    static var available: Bool { SystemLanguageModel.default.isAvailable }

    /// Whether unlocking, opening and disarming wait for a hold below the reply; the household's PIN is still asked for when it uses one.
    static let confirmKey = "assistant.confirmSensitive"

    static let listed: Set<String> = ["light", "switch", "fan", "thermostat", "lock", "cover", "binary_sensor", "sensor"]

    /// What it is doing for the question in flight, such as "Turning off the fan…", once it knows.
    private(set) var doing: String?

    @ObservationIgnored let store: HomeStore
    @ObservationIgnored private var actions: [AssistantReply.Action] = []
    @ObservationIgnored private var confirmations: [Confirmation] = []
    @ObservationIgnored private var session: LanguageModelSession?
    @ObservationIgnored private var unsure: [Device] = []
    @ObservationIgnored private var recent: [Device] = []
    @ObservationIgnored private var mentioned: [Device] = []
    @ObservationIgnored private var pointless = false
    @ObservationIgnored private var looked = false
    @ObservationIgnored private var offer: Offer?

    init(store: HomeStore) { self.store = store }

    /// Loads the model and the instructions for the next question ahead of it: when Home first loads, when Ask Hearth
    /// opens, in case the system unloaded it since, and with a fresh session after each answer.
    func prewarm() {
        guard Self.available else { return }
        let next = session ?? makeSession()
        next.prewarm()
        session = next
    }

    /// Answers a plain command, a question about the home's state or small talk at once, and says it did not catch a
    /// fragment with nothing to act on; nil for anything that needs a model.
    func quick(_ question: String) async -> Answer? {
        reset()
        let pending = offer
        offer = nil
        doing = guess(question)
        var text: String?
        if let pending { text = await settle(pending, question) }
        if text == nil { text = await command(question) }
        guard let text = text ?? (Self.unclear(question) ? "Sorry, I didn't catch that." : nil) else { return nil }
        remember()
        return Answer(text: text, actions: actions, confirmations: confirmations)
    }

    /// Streams Apple's on-device model's reply into `partial`. Each question gets a fresh session, so no earlier reply
    /// leaks into the next answer.
    func think(_ question: String, earlier: [AssistantTurn] = [], partial: (String) -> Void) async throws -> Answer {
        let said = earlier.map { "\($0.role == "user" ? "Person" : "Hearth"): \($0.text)" }
        var context = said.isEmpty ? question : "Conversation so far:\n\(said.joined(separator: "\n"))\n\nNow: \(question)"
        if !recentDevices.isEmpty { context += "\n(\"It\", \"them\" or \"that\" means \(ListFormatter.localizedString(byJoining: recentDevices.map(\.name))).)" }
        reset()
        let session = session ?? makeSession()
        defer {
            self.session = nil
            prewarm()
        }
        var text = ""
        for try await snapshot in session.streamResponse(to: context) {
            text = snapshot.content
            if !actions.isEmpty || !confirmations.isEmpty || !Self.claims(text) { partial(text) }
        }
        remember()
        if actions.isEmpty, confirmations.isEmpty, Self.claims(text), !looked || Self.commanding(question) { return await correct(question) }
        return Answer(text: text, actions: actions, confirmations: confirmations)
    }

    /// A reply that says what a device is doing, such as "The fan is off." or "Done.", rather than turning the question down.
    static func claims(_ text: String) -> Bool {
        !declines(text) && !Set(words(text)).isDisjoint(with: ["on", "off", "open", "opened", "closed", "locked", "unlocked", "done", "running", "stopped", "turned", "switched"])
    }

    private static func commanding(_ question: String) -> Bool {
        words(clause(question)).contains(where: verbs.contains)
    }

    /// What to say instead of a reply that claims a change nothing made: the command read loosely and carried out, or
    /// how the devices it was about really are.
    func correct(_ question: String) async -> Answer {
        reset()
        let line = Self.line(Self.words(Self.clause(question)))
        let parsed = line.firstMatch(of: /(?:turn|switch|put) (on|off) (.+)/).map { (String($0.2), String($0.1)) }
            ?? line.firstMatch(of: /(?:turn|switch|put) (.+?) (on|off)(?= |$)/).map { (String($0.1), String($0.2)) }
        if let (target, action) = parsed, let lines = await run(target, action, value: nil) {
            remember()
            return Answer(text: outcome(lines), actions: actions, confirmations: confirmations)
        }
        let devices = mentioned.isEmpty ? recentDevices : mentioned
        mentioned = devices
        remember()
        guard !devices.isEmpty else { return Answer(text: "I didn't change anything.", actions: [], confirmations: []) }
        let text = devices.map { "\(Self.the($0).capitalizedFirst) is still \(Self.condition($0))." }.joined(separator: " ")
        return Answer(text: text, actions: [], confirmations: [])
    }

    private static func condition(_ device: Device) -> String {
        guard device.available else { return "not responding" }
        return ["light", "switch", "fan"].contains(device.kind) ? device.isOn ? "on" : "off" : device.state.text.lowercased()
    }

    /// A reply that turns the question down or has nothing in it, which the server's assistant may answer instead.
    static func declines(_ text: String) -> Bool {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return line.isEmpty || line.firstMatch(of: /\b(?:i can[’']?t|i cannot|i[’']?m (?:not able|unable)|i am (?:not able|unable)|i don[’']?t (?:know|have)|i[’']?m sorry|sorry)\b/) != nil
    }

    /// The devices the server's assistant acted on, so a follow-up such as "turn it off" means them.
    func remember(_ actions: [AssistantReply.Action]) {
        recent = actions.compactMap { store.snapshot?.device($0.deviceId) }
    }

    /// The devices of the conversation's last change, for a follow-up when this assistant has none of its own.
    func recall(_ actions: [AssistantReply.Action]) {
        if recent.isEmpty { remember(actions) }
    }

    private var recentDevices: [Device] { recent.map { store.snapshot?.device($0.id) ?? $0 } }

    private func reset() {
        actions = []
        confirmations = []
        unsure = []
        mentioned = []
        pointless = false
        looked = false
    }

    private func remember() {
        if !mentioned.isEmpty { recent = mentioned }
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
            You are Hearth, a smart home assistant. Act at once; never ask permission. Every request to change a device \
            calls controlDevice, even when it was asked before or seems done already; run scenes with runScene, and call \
            getHomeState, filtered to what the question is about, before saying what anything is doing. Never say a device \
            changed, or is on, off, open, closed, locked or unlocked, unless a tool said so for this request. Answer only what was asked, in one short sentence of a few words from what the tools return; \
            never explain errors, give instructions or mention other devices. For something to happen later, such as in 5 minutes, pass afterSeconds and change nothing now. \
            If a tool says to confirm, reply only: Confirm below to proceed.
            Devices by room:
            \(rooms.joined(separator: "\n"))
            Scenes: \(scenes.isEmpty ? "none" : scenes.joined(separator: ", "))
            """
        )
    }

    // MARK: Commands without the model

    /// "Turn off the kitchen lights", "lock the front door", "dim the lamp to 30%", "set the bedroom to 21", "run good
    /// night", "is the front door locked", "in 5 minutes turn off the fan": when the words name something in the home, it acts or answers without a
    /// round trip to the model.
    private func command(_ question: String) async -> String? {
        let words = Self.words(Self.clause(question))
        var line = Self.line(words)
        if let reply = Self.smallTalk(line) { return reply }
        if let answer = answer(line.split(separator: " ").map(String.init)) { return answer }
        if let offered = comfort(line) { return offered }
        if let delay = Self.delay(in: &line) { return await later(line, after: delay) }
        let seconds = Self.duration(in: &line)
        var lines: [String]?
        if let match = line.wholeMatch(of: /(?:turn|switch) (on|off) (.+)/) {
            lines = await run(String(match.2), String(match.1), value: nil, for: seconds)
        } else if let match = line.wholeMatch(of: /(?:turn|switch) (.+) (on|off)/) {
            lines = await run(String(match.1), String(match.2), value: nil, for: seconds)
        } else if seconds != nil, let match = line.wholeMatch(of: /(?:run|start|keep) (.+?)(?: on| running)?/) {
            lines = await run(String(match.1), "on", value: nil, for: seconds)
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
        guard let lines else { return whichOne() }
        return outcome(lines, for: seconds)
    }

    private func outcome(_ lines: [String], for seconds: Int? = nil) -> String {
        if !confirmations.isEmpty { return "Confirm below to proceed." }
        let failed = actions.filter { !$0.ok }.map(\.name)
        guard actions.count == lines.count, failed.isEmpty else { return lines.count == 1 || failed.isEmpty ? lines[0] : "\(ListFormatter.localizedString(byJoining: failed)) didn't change." }
        return seconds.map { "Done, for \(Self.words($0))." } ?? "Done."
    }

    private static let filler: Set<String> = ["please", "can", "could", "you", "hey", "hearth"]

    private static let intents: Set<String> = [
        "turn", "switch", "set", "dim", "brighten", "lock", "unlock", "open", "close", "run", "start", "stop", "activate", "keep", "make",
        "on", "off", "up", "down", "warmer", "cooler", "what", "whats", "how", "hows", "is", "are", "which", "any", "who", "why", "when",
        "where", "tell", "show", "do", "does", "did", "should", "will", "help",
    ]

    /// A few words with nothing to do or ask, such as speech cut off at "in exactly" or "the bedroom".
    private static func unclear(_ question: String) -> Bool {
        let words = words(question).filter { !filler.contains($0) }
        return words.count <= 3 && words.allSatisfy { !intents.contains($0) }
    }

    private static func words(_ question: String) -> [String] {
        Search.terms(String(question.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "%" ? $0 : " " }))
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { !$0.isEmpty }
    }

    private static let verbs: Set<String> = ["turn", "switch", "set", "dim", "brighten", "lock", "unlock", "open", "close", "run", "start", "activate", "keep", "make"]

    private static let asides: Set<String> = ["actually", "just", "please", "okay", "ok", "hey", "hearth", "again"]

    /// The last sentence that asks for a change, so "It's not. It's turned on. Now turn it off." is "Now turn it off.", or all of it when none does.
    static func clause(_ question: String) -> String {
        let sentences = question.split(separator: /[.!?;]+(?=\s|$)|\n/).map(String.init)
        return sentences.last { words($0).contains(where: verbs.contains) } ?? question
    }

    /// The words without asides such as "actually", "never mind", "can you" or "now", wherever they are; a line of nothing
    /// else keeps them, so "okay" and "never mind" still get their small talk.
    private static func line(_ words: [String]) -> String {
        var words = Array(words.drop { filler.contains($0) })
        let phrased = words.joined(separator: " ").replacing(/(?:^| )(?:never ?mind|go ahead and|can you|could you|would you)(?= |$)/, with: "")
        var kept: [String] = []
        for word in phrased.split(separator: " ").map(String.init) {
            if word == "now", kept.last != "from" {
                if kept.last == "right" { kept.removeLast() }
            } else if !asides.contains(word) {
                kept.append(word)
            }
        }
        if !kept.isEmpty { return kept.joined(separator: " ") }
        while let last = words.last, ["please", "again"].contains(last) || last == "now" && words.dropLast().last != "from" {
            words.removeLast()
            if last == "now", words.last == "right" { words.removeLast() }
        }
        return words.joined(separator: " ")
    }

    /// What it is about to do for `question`, from the words alone, until a command or tool names the devices: the
    /// status the server's and the demo's assistants show throughout.
    private func guess(_ question: String) -> String? {
        let words = Self.words(Self.clause(question))
        var line = Self.line(words)
        if Self.delay(in: &line) != nil { return "Setting a timer…" }
        let seconds = Self.duration(in: &line)
        if let match = line.wholeMatch(of: /(?:turn|switch) (on|off) (.+)/) { return Self.doing(String(match.1), spoken(String(match.2)), value: nil, for: seconds) }
        if let match = line.wholeMatch(of: /(?:turn|switch) (.+) (on|off)/) { return Self.doing(String(match.2), spoken(String(match.1)), value: nil, for: seconds) }
        if seconds != nil, let match = line.wholeMatch(of: /(?:run|start|keep) (.+?)(?: on| running)?/) { return Self.doing("on", spoken(String(match.1)), value: nil, for: seconds) }
        if let match = line.wholeMatch(of: /(lock|unlock|open|close) (.+)/) { return Self.doing(String(match.1), spoken(String(match.2)), value: nil) }
        if let match = line.wholeMatch(of: /(set|dim|brighten) (.+) to (\d+(?:\.\d+)?)( ?%| percent| degrees)?/), let value = Double(match.3) {
            let unit = match.4.map { $0.contains("degrees") ? "°" : "%" } ?? ""
            return "\(match.1 == "dim" ? "Dimming" : match.1 == "brighten" ? "Brightening" : "Setting") the \(Self.bare(String(match.2))) to \(Temperature.format(value))\(unit)…"
        }
        if let match = line.wholeMatch(of: /(dim|brighten) (.+)/) { return "\(match.1 == "dim" ? "Dimming" : "Brightening") the \(Self.bare(String(match.2)))…" }
        if let match = line.wholeMatch(of: /(?:run|start|activate) (.+?)(?: scene)?/), let scene = scene(named: String(match.1)) { return "Running \(scene.name)…" }
        if let scene = scene(named: line), Search.terms(scene.name) == words { return "Running \(scene.name)…" }
        if words.contains(where: Set(["warmer", "cooler", "colder", "hotter", "heat", "ac", "thermostat", "temperature", "temp", "degrees"]).contains) {
            return line.firstMatch(of: /^(?:what|whats|how|hows|is|are)\b/) == nil ? "Changing the temperature…" : "Checking the temperature…"
        }
        if let match = line.wholeMatch(of: /(?:are )?(?:any|which) (.+?) (?:are )?(?:on|open|unlocked)/) { return "Checking the \(Self.bare(String(match.1)))…" }
        if let match = line.wholeMatch(of: /(?:is|are) (.+?) (?:locked|unlocked|open|closed|on|off)/) { return "Checking the \(Self.bare(String(match.1)))…" }
        return nil
    }

    /// Takes "for 10 minutes", "for an hour" or "for half an hour" off the end of `line`, as seconds.
    private static func duration(in line: inout String) -> Int? {
        guard let match = line.wholeMatch(of: /(.+?) for (\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty five|forty|sixty|ninety|half an?) (seconds?|secs?|minutes?|mins?|hours?|hrs?)/),
              let seconds = seconds(match.2, match.3) else { return nil }
        line = String(match.1)
        return seconds
    }

    /// Takes "in 5 minutes", "after an hour" or "10 minutes from now" out of `line`, before or after the command, as seconds.
    private static func delay(in line: inout String) -> Int? {
        guard let match = line.firstMatch(of: /(?:^| )(?:(?:in|after) (?:exactly |about |around |roughly |just )?(\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty five|forty|sixty|ninety|half an?) (seconds?|secs?|minutes?|mins?|hours?|hrs?)(?: from now)?|(\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty five|forty|sixty|ninety|half an?) (seconds?|secs?|minutes?|mins?|hours?|hrs?) from now)(?: and| then)?(?= |$)/),
              let count = match.1 ?? match.3, let unit = match.2 ?? match.4, let seconds = seconds(count, unit) else { return nil }
        line.removeSubrange(match.range)
        line = line.trimmingCharacters(in: .whitespaces)
        return seconds
    }

    private static func seconds(_ count: Substring, _ unit: Substring) -> Int? {
        let numbers = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "fifteen": 15,
                       "twenty": 20, "thirty": 30, "forty": 40, "forty five": 45, "sixty": 60, "ninety": 90]
        let scale = unit.hasPrefix("h") ? 3600.0 : unit.hasPrefix("m") ? 60 : 1
        let value = count.hasPrefix("half") ? 0.5 : Double(Int(count) ?? numbers[String(count)] ?? 0)
        let seconds = Int(value * scale)
        return seconds > 0 && seconds <= 12 * 3600 ? seconds : nil
    }

    private static func words(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }

    private static func smallTalk(_ line: String) -> String? {
        if line.isEmpty || line.wholeMatch(of: /(?:hi|hello|hey|yo|good (?:morning|afternoon|evening))(?: there)?/) != nil { return "Hi. What can I do?" }
        if line.wholeMatch(of: /(?:thank you|thank u|thanks|thx|ty|cheers|ta)(?: (?:so much|very much|a lot|again|hearth))*/) != nil { return "You're welcome." }
        if line.wholeMatch(of: /(?:ok|okay|k|great|perfect|nice|cool|awesome|good|got it|sounds good|never ?mind|that s all|that s it)(?: thanks| thank you)?/) != nil { return "Okay." }
        return nil
    }

    /// "I'm getting cold" offers to turn off a fan that is on, the last one talked about first, or else to raise the
    /// thermostat a degree; "I'm hot" mirrors it.
    private func comfort(_ line: String) -> String? {
        let feeling = /(?:^| )(?:i m|im|i am|i feel|feeling|getting|it s|its) (?:(?:getting|feeling|quite|so|really|very|a bit|a little|kind of|pretty|too|way too) )*(cold|chilly|freezing|hot|warm|boiling|roasting|sweating)(?: |$)/
        guard let match = line.firstMatch(of: feeling) else { return nil }
        let cold = ["cold", "chilly", "freezing"].contains(match.1)
        let devices = recentDevices + (store.snapshot?.devices ?? [])
        if let fan = devices.first(where: { $0.available && $0.isOn == cold && ($0.kind == "fan" || $0.kind == "switch" && Self.words($0.name).contains("fan")) }) {
            return propose(Offer(device: fan, action: cold ? "off" : "on", value: nil), "Want me to turn \(cold ? "off" : "on") \(Self.the(fan))?")
        }
        let thermostats = devices.filter { if case .thermostat(let e) = $0 { $0.available && e.mode != "off" && e.target != nil } else { false } }
        let preferred = thermostats.first { if case .thermostat(let e) = $0 { [cold ? "heat" : "cool", "auto", "heat_cool"].contains(e.mode) } else { false } } ?? thermostats.first
        guard let thermostat = preferred, case .thermostat(let e) = thermostat, let target = e.target else { return nil }
        let next = min(e.max, max(e.min, target + (cold ? 1 : -1)))
        guard next != target else { return nil }
        return propose(Offer(device: thermostat, action: "temperature", value: next), "Want me to \(cold ? "raise" : "lower") \(Self.the(thermostat)) to \(Temperature.format(next))°?")
    }

    private func propose(_ next: Offer, _ question: String) -> String {
        offer = next
        mentioned = [next.device]
        return question
    }

    /// The reply to an offer: a yes carries it out and a no lets it go; anything else is a new question.
    private func settle(_ pending: Offer, _ question: String) async -> String? {
        let line = Self.words(question).joined(separator: " ")
        if line.wholeMatch(of: /(?:yes|yeah|yep|yup|sure|ok|okay|please|do it|go ahead|sounds good|definitely|absolutely|alright|all right)(?: (?:yes|please|sure|thanks|thank you|do it|go ahead|that would be great))*/) != nil {
            let device = store.snapshot?.device(pending.device.id) ?? pending.device
            mentioned = [device]
            doing = Self.doing(pending.action, device.name, value: pending.value, from: [device])
            return outcome(await apply([device], pending.action, value: pending.value))
        }
        if line.wholeMatch(of: /(?:no|nope|nah|no thanks|no thank you|don t|leave it|it s fine|that s fine|never ?mind)/) != nil { return "Okay." }
        return nil
    }

    private func run(_ target: String, _ action: String, value: Double?, for seconds: Int? = nil) async -> [String]? {
        let name = Self.bare(target)
        var devices = resolve(name, kinds: Self.kinds(action))
        if devices.isEmpty, seconds != nil { devices = thermostatFans(name, action) }
        guard !devices.isEmpty else { return nil }
        doing = Self.doing(action, spoken(name), value: value, for: seconds, from: devices)
        return await apply(devices, action, value: value, for: seconds)
    }

    /// "Run the fan for 20 minutes" in a home whose only fan is the thermostat's.
    private func thermostatFans(_ name: String, _ action: String) -> [Device] {
        guard action == "on", Search.terms(name).contains(where: { $0.hasPrefix("fan") }) else { return [] }
        let thermostats = (store.snapshot?.devices ?? []).filter { if case .thermostat(let e) = $0 { !e.fanModes.isEmpty } else { false } }
        let room = Search.terms(name).filter { !$0.hasPrefix("fan") }
        let inRoom = thermostats.filter { device in room.allSatisfy { (Search.terms(device.room ?? "") + Search.terms(device.name)).contains($0) } }
        return inRoom.isEmpty ? Array(thermostats.prefix(1)) : inRoom
    }

    private static func bare(_ target: String) -> String {
        target.replacing(/^(?:all |every )?(?:the |my |our )/, with: "")
    }

    private static func doing(_ action: String, _ target: String, value: Double?, for seconds: Int? = nil, from devices: [Device] = []) -> String {
        let target = "the \(bare(target.lowercased()))"
        let span = seconds.map { " for \(words($0))" } ?? ""
        let dimming = value.map { value in devices.isEmpty || devices.contains { $0.level > value } } ?? true
        return switch (action, value) {
        case ("brightness", let value?): "\(dimming ? "Dimming" : "Brightening") \(target) to \(Int(value.rounded()))%…"
        case ("brightness", nil): "Dimming \(target)…"
        case ("temperature", let value?): "Setting \(target) to \(Temperature.format(value))°…"
        case ("temperature", nil): "Changing the temperature…"
        case ("on", _) where seconds != nil: "Running \(target)\(span)…"
        case ("on", _), ("off", _): "Turning \(action) \(target)\(span)…"
        case ("lock", _): "Locking \(target)…"
        case ("unlock", _): "Unlocking \(target)…"
        case ("open", _): "Opening \(target)…"
        case ("close", _): "Closing \(target)…"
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

    fileprivate func control(_ names: [String], _ action: String, value: Double?, for seconds: Int?, after delay: Int?) async -> String {
        let kinds = Self.kinds(action)
        var devices = names.flatMap { resolve($0, kinds: kinds) }
        if let delay {
            guard ["on", "off"].contains(action) else { return "Only on or off can wait." }
            guard !devices.isEmpty else { return whichOne() ?? "No \(kinds.sorted().joined(separator: " or ")) matches \(names.joined(separator: ", "))." }
            return await schedule(devices, on: action == "on", after: min(12 * 3600, max(1, delay)))
        }
        if devices.isEmpty, action == "temperature", let thermostat = store.snapshot?.devices.first(where: { $0.kind == "thermostat" }) { devices = [thermostat] }
        if devices.isEmpty, seconds != nil { devices = names.flatMap { thermostatFans($0, action) } }
        let named = devices.isEmpty ? names : devices.map(\.name)
        doing = Self.doing(action, ListFormatter.localizedString(byJoining: named), value: value, for: seconds.map { min(12 * 3600, max(1, $0)) }, from: devices)
        guard !devices.isEmpty else { return whichOne() ?? "No \(kinds.sorted().joined(separator: " or ")) matches \(names.joined(separator: ", "))." }
        return await apply(devices, action, value: value, for: seconds.map { min(12 * 3600, max(1, $0)) }).joined(separator: " ")
    }

    private func apply(_ devices: [Device], _ action: String, value: Double?, for seconds: Int? = nil) async -> [String] {
        var lines: [String] = []
        for device in Set(devices).sorted(by: { $0.name < $1.name }) {
            let command: DeviceCommand? = switch (action, device) {
            case ("on", .thermostat) where seconds != nil: .thermostatFanTimer(min(720, max(1, Int((Double(seconds ?? 0) / 60).rounded(.up)))))
            case ("on", _), ("off", _): .power(action == "on")
            case ("brightness", .light(let light)) where light.base.available && light.fields.dimmable: value.map { .brightness(min(100, max(0, $0))) }
            case ("temperature", _): value.map { .targetTemperature($0) }
            case ("lock", _), ("unlock", _): .lock(action == "lock")
            case ("open", _), ("close", _): .cover(action)
            default: nil
            }
            guard let command else { lines.append("\(device.name) cannot do that."); continue }
            guard let seconds, case .power(let on) = command else { lines.append(await send(device, command)); continue }
            let until: Date
            do {
                until = try await timer(device, on: !on, after: seconds)
            } catch {
                actions.append(.init(deviceId: device.id, name: device.name, summary: "No timer", ok: false))
                lines.append(Self.noTimer(device, error))
                continue
            }
            let line = await send(device, command)
            guard actions.last?.deviceId == device.id, actions.last?.ok == true else { lines.append(line); continue }
            if on, !store.isDemo { LiveActivityCenter.deviceTimer(device, until: until) }
            lines.append(line + " It turns \(on ? "off" : "on") in \(Self.words(seconds)).")
        }
        return lines
    }

    /// "In 5 minutes, turn off the fan": nothing changes now; the switch is left to a timer.
    private func later(_ line: String, after seconds: Int) async -> String {
        let parsed = line.wholeMatch(of: /(?:turn|switch) (on|off) (.+)/).map { (String($0.1), String($0.2)) }
            ?? line.wholeMatch(of: /(?:turn|switch) (.+) (on|off)/).map { (String($0.2), String($0.1)) }
        guard let (action, target) = parsed else { return "I can only switch things on or off later." }
        let devices = resolve(Self.bare(target), kinds: Self.kinds(action))
        guard !devices.isEmpty else { return whichOne() ?? "I couldn't find \(Self.bare(target)) to turn \(action) later." }
        return await schedule(devices, on: action == "on", after: seconds)
    }

    fileprivate func schedule(_ devices: [Device], on: Bool, after seconds: Int) async -> String {
        let verb = on ? "on" : "off"
        var scheduled: [String] = []
        var failure: String?
        for device in Set(devices).sorted(by: { $0.name < $1.name }) {
            doing = "Setting a timer for \(device.name)…"
            do {
                let until = try await timer(device, on: on, after: seconds)
                if !on, device.isOn, !store.isDemo { LiveActivityCenter.deviceTimer(device, until: until) }
                actions.append(.init(deviceId: device.id, name: device.name, summary: "\(on ? "On" : "Off") in \(Self.words(seconds))", ok: true))
                scheduled.append(device.name)
            } catch {
                actions.append(.init(deviceId: device.id, name: device.name, summary: "No timer", ok: false))
                failure = failure ?? Self.noTimer(device, error)
            }
        }
        guard !scheduled.isEmpty else { return failure ?? "" }
        let missed = actions.filter { !$0.ok }.map(\.name)
        return "I'll turn \(verb) \(ListFormatter.localizedString(byJoining: scheduled)) in \(Self.words(seconds))\(missed.isEmpty ? "" : ", but not \(ListFormatter.localizedString(byJoining: missed))")."
    }

    private static func noTimer(_ device: Device, _ error: Error) -> String {
        if device.isHomeKit { return (error as? APIError)?.status == 503 ? "Timers need an Apple home hub." : "I couldn't set a timer for \(device.name)." }
        return error is APIError ? "Timers aren't set up on your Hearth server yet." : "I couldn't set a timer for \(device.name)."
    }

    /// Switches a device once `seconds` pass, on the server or the Apple Home hub so it happens with the app closed, or
    /// here in the demo, returning when it will.
    private func timer(_ device: Device, on: Bool, after seconds: Int) async throws -> Date {
        if device.isHomeKit { return try await HomeKitDevices.shared.switchLater(device, on: on, after: seconds) }
        if store.isDemo {
            Task { [store] in
                try? await Task.sleep(for: .seconds(seconds))
                if let current = store.snapshot?.device(device.id) { try? await store.send(current, .power(on)) }
            }
        } else {
            try await store.perform("switchLater", .string(device.id), .bool(on), .number(Double(seconds)))
        }
        return Date().addingTimeInterval(Double(seconds))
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
            return "\(scene.name) didn't run."
        }
    }

    fileprivate func state(_ filter: String?) -> String {
        looked = true
        doing = filter.map { "Checking the \(Self.bare($0.lowercased()))…" } ?? "Checking the home…"
        let devices = relevant(filter)
        guard !devices.isEmpty else { return "Nothing in the home matches \(filter ?? "that")." }
        return devices.map(Self.reading).joined(separator: "\n")
    }

    private func send(_ device: Device, _ command: DeviceCommand) async -> String {
        let confirm = UserDefaults.standard.object(forKey: Self.confirmKey) as? Bool ?? true
        if device.isSensitive(command), confirm || !device.isHomeKit && store.snapshot?.openMethod == "pin" {
            confirmations.append(Confirmation(device: device, command: command))
            return "Not done yet: the person must confirm below."
        }
        do {
            try await store.send(device, command)
            let done = store.snapshot?.device(device.id) ?? device.applying(command)
            actions.append(.init(deviceId: device.id, name: device.name, summary: done.state.text, ok: true))
            return "\(device.name) is now \(done.state.text)."
        } catch {
            actions.append(.init(deviceId: device.id, name: device.name, summary: "Failed", ok: false))
            return "\(device.name) didn't respond."
        }
    }

    /// A device by its name, every device in a named room, or every device of a kind ("lights"), narrowed to `kinds`. Names
    /// are split into words as the question is, so "Zain's fan" matches "zain s fan".
    func resolve(_ name: String, kinds: Set<String>?) -> [Device] {
        let terms = Self.words(name)
        if Self.pointing(terms) {
            let known = recentDevices.filter { kinds?.contains($0.kind) ?? true }
            if known.isEmpty { pointless = true }
            return known
        }
        var found = match(terms, kinds: kinds)
        let named = terms.filter { $0 != "the" }
        if found.count > 1, named.count == 1, case let known = found.filter({ device in device.kind == named[0] && recent.contains { $0.id == device.id } }), !known.isEmpty { found = known }
        mentioned += found.filter { !mentioned.contains($0) }
        return found
    }

    private static let pointers: Set<String> = ["it", "them", "that", "those", "this", "these", "same", "both"]
    private static let pointerFiller: Set<String> = ["the", "all", "one", "ones", "device", "devices", "of", "too", "as", "well", "back", "again", "up", "down"]

    /// "It", "them", "that one" or "the same": words that mean the devices of the last command or answer.
    private static func pointing(_ terms: [String]) -> Bool {
        terms.contains(where: pointers.contains) && terms.allSatisfy { pointers.contains($0) || pointerFiller.contains($0) }
    }

    /// The last command's devices for "it" or "them", or `target` as said.
    private func spoken(_ target: String) -> String {
        Self.pointing(Self.words(target)) && !recentDevices.isEmpty ? ListFormatter.localizedString(byJoining: recentDevices.map(\.name)) : target
    }

    private func match(_ terms: [String], kinds: Set<String>?) -> [Device] {
        let devices = (store.snapshot?.devices ?? []).filter { kinds?.contains($0.kind) ?? true }
        guard !terms.isEmpty else { return [] }
        if let exact = devices.first(where: { Self.words($0.name) == terms }) { return [exact] }
        let room = devices.filter { Self.words($0.room ?? "") == terms }
        if !room.isEmpty { return room }
        let mentioned = devices.filter { device in terms.contains { $0.hasPrefix(device.kind) } }
        let words = terms.filter { term in !["the", "all", "every"].contains(term) && !devices.contains { term.hasPrefix($0.kind) } }
        guard !words.isEmpty else { return mentioned }
        let pool = mentioned.isEmpty ? devices : mentioned
        let named = pool.filter { device in words.allSatisfy((Self.words(device.name) + Self.words(device.room ?? "")).contains) }
        return named.isEmpty ? closest(words, in: pool) : named
    }

    private static let ignored: Set<String> = ["the", "a", "an", "my", "our", "all", "every", "s", "please", "to", "of", "back"]

    /// The one device whose name and room best fit words misheard or misspelt, such as "Zane's standing thin"; none when
    /// nothing fits well enough, and none but `unsure` set when two fit about as well.
    private func closest(_ words: [String], in pool: [Device]) -> [Device] {
        let query = words.filter { !Self.ignored.contains($0) }
        guard !query.isEmpty else { return [] }
        let scored = pool.map { device in
            let name = Self.words(device.name).filter { !Self.ignored.contains($0) }
            let known = name + Self.words(device.room ?? "")
            let hits = query.map { word in known.map { Self.similarity(word, $0) }.max() ?? 0 }.reduce(0, +) / Double(query.count)
            let covered = Double(name.filter { part in query.contains { Self.similarity($0, part) > 0 } }.count) / Double(max(1, name.count))
            return (device: device, score: hits * 0.9 + covered * 0.1)
        }
        .filter { $0.score >= 0.6 }
        .sorted { $0.score > $1.score }
        guard let best = scored.first else { return [] }
        let close = scored.filter { $0.score >= best.score - 0.1 }.map(\.device)
        if close.count > 1 { unsure = close; return [] }
        return [best.device]
    }

    /// "Which one: Zain's desk fan or Zain's standing fan?" after a name that fit more than one device.
    private func whichOne() -> String? {
        if pointless { return "Which device?" }
        let names = unsure.map(\.name).sorted()
        guard let last = names.last, names.count > 1 else { return nil }
        return "Which one: \(names.dropLast().joined(separator: ", ")) or \(last)?"
    }

    /// How alike two folded words are, from 1 for the same word down to 0: a plural, one letter off, then the same sound.
    static func similarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let shorter = min(a.count, b.count)
        guard shorter >= 3, a.allSatisfy(\.isLetter), b.allSatisfy(\.isLetter) else { return 0 }
        if abs(a.count - b.count) <= 2, a.hasPrefix(b) || b.hasPrefix(a) { return 0.9 }
        if shorter >= 4, oneEdit(Array(a), Array(b)) { return 0.8 }
        return sound(a) == sound(b) ? 0.7 : 0
    }

    private static func oneEdit(_ a: [Character], _ b: [Character]) -> Bool {
        guard abs(a.count - b.count) <= 1 else { return false }
        guard let i = a.indices.first(where: { $0 >= b.count || a[$0] != b[$0] }) ?? (b.count > a.count ? a.count : nil) else { return true }
        if a.count == b.count { return a[(i + 1)...] == b[(i + 1)...] }
        return a.count > b.count ? a[(i + 1)...] == b[i...] : a[i...] == b[(i + 1)...]
    }

    /// Soundex, so "Zane" and "Zain" sound alike.
    private static func sound(_ word: String) -> String {
        let groups = ["bfpv", "cgjkqsxz", "dt", "l", "mn", "r"]
        let code = { (letter: Character) in groups.firstIndex { $0.contains(letter) } }
        guard let first = word.first else { return "" }
        var key = String(first)
        var last = code(first)
        for letter in word.dropFirst() {
            let next = code(letter)
            if let next, next != last { key += String(next) }
            if letter != "h" && letter != "w" { last = next }
        }
        return String(key.prefix(4))
    }
}

private struct ControlTool: Tool {
    let name = "controlDevice"
    let description = "Switches, dims, locks, opens or closes devices, or sets a thermostat; switches back after a duration, or switches only later, if asked."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "Device names from the list, or a room name for every match in it")
        var devices: [String]
        @Guide(.anyOf(["on", "off", "brightness", "temperature", "lock", "unlock", "open", "close"]))
        var action: String
        @Guide(description: "Brightness 0 to 100, or the target temperature")
        var value: Double?
        @Guide(description: "For on or off with a duration, such as for 5 minutes, the seconds until it switches back (300)")
        var forSeconds: Int?
        @Guide(description: "For on or off later, such as in 5 minutes, the seconds to wait (300); nothing changes until then")
        var afterSeconds: Int?
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.control(arguments.devices, arguments.action, value: arguments.value, for: arguments.forSeconds, after: arguments.afterSeconds)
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
