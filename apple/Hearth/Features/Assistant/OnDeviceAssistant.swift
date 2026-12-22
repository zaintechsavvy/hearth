import Foundation
import FoundationModels

/// Ask Hearth's plain commands, and Apple's on-device model for the rest whenever Apple Intelligence is ready. Its tools act through `HomeStore`,
/// so the server's PIN and guest rules still apply, and an unlock or open comes back as a `confirmation` for the sheet
/// to hold or take the PIN for, unless the person turned that off and no PIN is needed.
///
/// One model session lasts a conversation, so follow-ups read against what came before; turns answered without the
/// model are passed to it with the next question. Devices are named as `AssistantCatalog` names them.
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

    /// What a question asked for, kept while it waits on "which one"; no action when it only asked about state.
    private struct Request {
        var action: String?
        var value: Double?
        var seconds: Int?
        var delay: Int?
    }

    private struct Choice {
        let options: [Device]
        let request: Request
    }

    struct Answer {
        var text: String
        var actions: [AssistantReply.Action]
        var confirmations: [Confirmation]
    }

    static var available: Bool { SystemLanguageModel.default.isAvailable }

    /// Whether unlocking, opening and disarming wait for a hold below the reply; the household's PIN is still asked for when it uses one.
    static let confirmKey = "assistant.confirmSensitive"

    static let listed: Set<String> = ["light", "switch", "fan", "thermostat", "lock", "cover", "binary_sensor", "sensor", "media_player"]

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
    @ObservationIgnored private var choice: Choice?
    @ObservationIgnored private var asking: Request?
    @ObservationIgnored private var unseen: [String] = []
    @ObservationIgnored private var built: (revision: Int, catalog: AssistantCatalog)?

    init(store: HomeStore) { self.store = store }

    /// Built once per home snapshot, since a question reads it many times.
    var catalog: AssistantCatalog {
        if let built, built.revision == store.revision { return built.catalog }
        let catalog = AssistantCatalog(store.snapshot)
        built = (store.revision, catalog)
        return catalog
    }

    /// Loads the model and the instructions ahead of the first question, as Ask Hearth opens. Never at launch: loading the
    /// model then competes with the first seconds of scrolling.
    func prewarm() {
        guard Self.available else { return }
        let next = session ?? makeSession()
        next.prewarm()
        session = next
    }

    /// Starts a new conversation, as Ask Hearth opens: nothing said before carries over.
    func begin() {
        session = nil
        unseen = []
        offer = nil
        choice = nil
        recent = []
        prewarm()
    }

    /// Answers a plain command, a question about the home's state, small talk, or the answer to its own question at
    /// once; nil for anything that needs a model.
    func quick(_ question: String) async -> Answer? {
        reset()
        let pendingOffer = offer, pendingChoice = choice
        offer = nil
        choice = nil
        doing = guess(question)
        var text: String?
        if let pendingChoice { text = await settle(pendingChoice, question) }
        if text == nil, let pendingOffer { text = await settle(pendingOffer, question) }
        if text == nil { text = await command(question) }
        guard let text else { return nil }
        remember()
        note("Person: \(question)", "Hearth: \(text)")
        return Answer(text: text, actions: actions, confirmations: confirmations)
    }

    /// Streams Apple's on-device model's reply into `partial`, in the conversation's session. Each reply reads the whole
    /// session again, so after a few turns, or when the context window fills, it goes on in a new session that keeps
    /// the instructions and the last few exchanges without their tool calls.
    func think(_ question: String, partial: (String) -> Void) async throws -> Answer {
        let prompt = unseen.isEmpty ? question : "Said since your last reply:\n\(unseen.joined(separator: "\n"))\n\nThe person now says: \(question)"
        let current = session ?? makeSession()
        session = current
        var text: String
        do {
            text = try await respond(current, prompt, question, partial)
        } catch let error where Self.overflowed(error) {
            let next = makeSession(continuing: current.transcript)
            session = next
            text = try await respond(next, prompt, question, partial)
        }
        unseen = []
        if let session, session.transcript.count > Self.longest { self.session = makeSession(continuing: session.transcript) }
        remember()
        if actions.isEmpty, confirmations.isEmpty, Self.suspect(text, looked: looked, question: question) {
            let corrected = await correct(question)
            note("Hearth, correcting that: \(corrected.text)")
            return corrected
        }
        return Answer(text: text, actions: actions, confirmations: confirmations)
    }

    private static let longest = 12

    private func respond(_ session: LanguageModelSession, _ prompt: String, _ question: String, _ partial: (String) -> Void) async throws -> String {
        reset()
        var text = ""
        for try await snapshot in session.streamResponse(to: prompt) {
            text = snapshot.content
            if !actions.isEmpty || !confirmations.isEmpty || !Self.suspect(text, looked: looked, question: question) { partial(text) }
        }
        return text
    }

    private static func overflowed(_ error: any Error) -> Bool {
        if let error = error as? LanguageModelSession.GenerationError, case .exceededContextWindowSize = error { return true }
        if #available(iOS 27, *), let error = error as? LanguageModelError, case .contextSizeExceeded = error { return true }
        return false
    }

    /// A reply that says something changed, or what a device is doing, though no tool did so or said so this turn. A
    /// question back, such as which lamp, is not one, though what comes before it may be.
    static func suspect(_ text: String, looked: Bool, question: String) -> Bool {
        let line = text.lowercased().replacing(Pattern.trailingQuestion, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !declines(text) else { return false }
        if line.firstMatch(of: Pattern.claimsChange) != nil { return true }
        guard !looked else { return false }
        return commanding(question) && claims(text) || line.firstMatch(of: Pattern.claimsState) != nil
    }

    /// A reply that says what a device is doing, such as "The fan is off." or "Done.", rather than turning the question down.
    static func claims(_ text: String) -> Bool {
        !declines(text) && !Set(words(text)).isDisjoint(with: ["on", "off", "open", "opened", "closed", "locked", "unlocked", "done", "running", "stopped", "turned", "switched"])
    }

    private static func commanding(_ question: String) -> Bool {
        words(clause(question)).contains(where: verbs.contains)
    }

    /// What to say instead of a reply that claims a change nothing made, or a state no tool read: the command read
    /// loosely and carried out, the question answered from the home, or how the devices it was about really are.
    func correct(_ question: String) async -> Answer {
        reset()
        let line = Self.line(Self.words(Self.clause(question)))
        let parsed = line.firstMatch(of: Pattern.putPowerFirst).map { (String($0.2), String($0.1)) }
            ?? line.firstMatch(of: Pattern.putPowerLast).map { (String($0.1), String($0.2)) }
        if let (target, action) = parsed, let lines = await run(target, action, value: nil) {
            remember()
            return Answer(text: outcome(lines), actions: actions, confirmations: confirmations)
        }
        if !Self.commanding(question) {
            let text = answer(line.split(separator: " ").map(String.init)) ?? glance()
            remember()
            return Answer(text: text, actions: [], confirmations: [])
        }
        let devices = Array((mentioned.isEmpty ? recentDevices : mentioned).prefix(3))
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
        return line.isEmpty || line.firstMatch(of: Pattern.declines) != nil
    }

    /// The devices the server's assistant acted on, so a follow-up such as "turn it off" means them.
    func remember(_ actions: [AssistantReply.Action]) {
        let catalog = catalog
        recent = actions.compactMap { catalog.device($0.deviceId) }
    }

    /// A turn the server's assistant answered, which the model hears of with the next question.
    func heard(_ question: String, _ reply: AssistantReply) {
        remember(reply.actions)
        note("Person: \(question)", "Hearth: \(reply.reply)")
    }

    private func note(_ lines: String...) {
        unseen = Array((unseen + lines).suffix(8))
    }

    /// The devices of the conversation's last change, for a follow-up when this assistant has none of its own.
    func recall(_ actions: [AssistantReply.Action]) {
        if recent.isEmpty { remember(actions) }
    }

    private var recentDevices: [Device] {
        let catalog = catalog
        return recent.map { catalog.device($0.id) ?? $0 }
    }

    private func reset() {
        actions = []
        confirmations = []
        unsure = []
        mentioned = []
        pointless = false
        looked = false
        asking = nil
    }

    /// The devices an answer was about, so "turn them off" next means them.
    func focus(_ devices: [Device]) {
        mentioned = devices
    }

    private func remember() {
        if !mentioned.isEmpty { recent = mentioned }
    }

    private func makeSession(continuing transcript: Transcript? = nil) -> LanguageModelSession {
        let tools: [any Tool] = [ControlTool(assistant: self), SceneTool(assistant: self), StateTool(assistant: self)]
        guard let transcript else { return LanguageModelSession(tools: tools, instructions: instructions()) }
        let said = transcript.filter { entry in
            switch entry {
            case .prompt, .response: true
            default: false
            }
        }
        let opening = transcript.prefix { if case .instructions = $0 { true } else { false } }
        let next = LanguageModelSession(tools: tools, transcript: Transcript(entries: Array(opening) + said.suffix(6)))
        next.prewarm()
        return next
    }

    private func instructions() -> String {
        let devices = catalog.devices.filter { Self.listed.contains($0.kind) && $0.base.isAuxiliary != true }
        var budget = 2400
        let rooms = Dictionary(grouping: devices) { $0.room ?? "Other" }
            .sorted { $0.key < $1.key }
            .map { room, devices in "\(room): \(devices.map(\.name).joined(separator: ", "))" }
            .prefix { budget -= $0.count; return budget >= 0 }
        let scenes = (store.snapshot?.scenes ?? []).prefix(20).map(\.name)
        return """
        You are Hearth, the assistant in this home's app. Talk like a friendly, capable person at home: natural, warm and brief, \
        usually one short sentence, with no question at the end unless you need an answer. Remember the conversation; "it", "that" or "them" mean what was last talked about.
        Use the tools for anything about the home, and say you don't know when they don't tell you. Call controlDevice for every change, music included, even one asked for before; \
        runScene for a scene the person asks for or clearly means, never as a stand-in; getHomeState before saying what anything is doing, such as what is on, the temperature, or whether \
        a door is open. Never say something changed, or what state it is in, unless a tool said so in this reply. Act without \
        asking permission. If a tool asks which one, ask the person that. If a tool says to confirm, reply only: Confirm below to proceed. \
        For something later, such as in 5 minutes, pass afterSeconds and change nothing now. Chat briefly about anything else, but you can only control this home.
        Devices by room:
        \(rooms.joined(separator: "\n"))
        Scenes: \(scenes.isEmpty ? "none" : scenes.joined(separator: ", "))
        """
    }

    // MARK: Commands without the model

    /// "Turn off the kitchen lights", "lock the front door", "dim the lamp to 30%", "set the bedroom to 21", "run good
    /// night", "is the front door locked", "in 5 minutes turn off the fan": when the words name something in the home, it acts or answers without a
    /// round trip to the model.
    private func command(_ question: String) async -> String? {
        let words = Self.words(Self.clause(question))
        var line = Self.line(words).replacing(Pattern.turnOfTypo) { "\($0.1) off " }
        if let reply = Self.smallTalk(line) { return reply }
        if let answer = answer(line.split(separator: " ").map(String.init)) { return answer }
        if let offered = comfort(line) { return offered }
        if let delay = Self.delay(in: &line) { return await later(line, after: delay) }
        if let request = MediaRequest.parse(line), let reply = await playback(request) { return reply }
        if let reply = await adjust(line) { return reply }
        let seconds = Self.duration(in: &line)
        var lines: [String]?
        if let match = line.wholeMatch(of: Pattern.turnPowerFirst) {
            lines = await run(String(match.2), String(match.1), value: nil, for: seconds)
        } else if let match = line.wholeMatch(of: Pattern.turnPowerLast) {
            lines = await run(String(match.1), String(match.2), value: nil, for: seconds)
        } else if seconds != nil, let match = line.wholeMatch(of: Pattern.runFor) {
            lines = await run(String(match.1), "on", value: nil, for: seconds)
        } else if let match = line.wholeMatch(of: Pattern.lockAction) {
            lines = await run(String(match.2), String(match.1), value: nil)
        } else if let match = line.wholeMatch(of: Pattern.setTo), let value = Double(match.3) {
            if match.1 == "set", match.4.map({ $0.contains("degrees") }) ?? true { lines = await run(String(match.2), "temperature", value: value) }
            if lines == nil, match.4.map({ !$0.contains("degrees") }) ?? true { lines = await run(String(match.2), "brightness", value: value) }
        } else if let match = line.wholeMatch(of: Pattern.runScene), scene(named: String(match.1)) != nil {
            lines = [await scene(String(match.1))]
        } else if let scene = scene(named: line), Search.terms(scene.name) == words {
            lines = [await self.scene(line)]
        }
        guard let lines else { return whichOne() }
        return outcome(lines, for: seconds)
    }

    /// "Lower the bedroom thermostat by two degrees", "turn up the heat": the target moved from where it is.
    private func adjust(_ line: String) async -> String? {
        guard let match = line.wholeMatch(of: Pattern.nudge) else { return nil }
        let name = Self.bare(String(match.2))
        var devices = resolve(name, kinds: ["thermostat"])
        if devices.isEmpty, Set(Self.words(name)).isSubset(of: ["temperature", "temp", "heat", "heating", "ac", "thermostat", "air", "conditioning"]) {
            devices = Array(catalog.devices.filter { if case .thermostat(let e) = $0 { e.target != nil } else { false } }.prefix(1))
        }
        guard let device = devices.first, case .thermostat(let e) = device, let target = e.target else { return nil }
        let numbers: [String: Double] = ["a": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5]
        let step: Double = match.3.flatMap { Double($0) ?? numbers[String($0)] } ?? 1
        let up = ["raise", "increase", "turn up", "bump up"].contains(String(match.1))
        let next = min(e.max, max(e.min, target + (up ? step : -step)))
        mentioned = [device]
        doing = Self.doing("temperature", device.name, value: next)
        let lines = await apply([device], "temperature", value: next)
        return actions.last?.ok == true ? "\(Self.the(device).capitalizedFirst) is now set to \(Temperature.format(next))°." : outcome(lines)
    }

    private func outcome(_ lines: [String], for seconds: Int? = nil) -> String {
        if !confirmations.isEmpty { return "Confirm below to proceed." }
        let failed = actions.filter { !$0.ok }.map(\.name)
        guard actions.count == lines.count, failed.isEmpty else { return lines.count == 1 || failed.isEmpty ? lines[0] : "\(ListFormatter.localizedString(byJoining: failed)) didn't change." }
        return seconds.map { "Done, for \(Self.words($0))." } ?? "Done."
    }

    private static let filler: Set<String> = ["please", "can", "could", "you", "hey", "hearth", "and", "so", "then"]

    private static let intents: Set<String> = [
        "turn", "switch", "set", "dim", "brighten", "lock", "unlock", "open", "close", "run", "start", "stop", "activate", "keep", "make",
        "on", "off", "up", "down", "warmer", "cooler", "what", "whats", "how", "hows", "is", "are", "which", "any", "who", "why", "when",
        "where", "tell", "show", "do", "does", "did", "should", "will", "help",
    ]

    /// A few words with nothing to do or ask, such as speech cut off at "in exactly" or "the bedroom".
    static func unclear(_ question: String) -> Bool {
        let words = words(question).filter { !filler.contains($0) }
        return words.count <= 3 && words.allSatisfy { !intents.contains($0) }
    }

    private static func words(_ question: String) -> [String] {
        Search.terms(String(question.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "%" ? $0 : " " }))
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { !$0.isEmpty }
    }

    private static let verbs: Set<String> = ["turn", "switch", "set", "dim", "brighten", "lock", "unlock", "open", "close", "run", "start", "activate", "keep", "make"]

    private static let asides: Set<String> = ["actually", "just", "please", "okay", "ok", "hey", "hearth", "again", "still", "too", "also"]

    /// The last sentence that asks for a change, so "It's not. It's turned on. Now turn it off." is "Now turn it off.", or all of it when none does.
    static func clause(_ question: String) -> String {
        let sentences = question.split(separator: Pattern.sentence).map(String.init)
        return sentences.last { words($0).contains(where: verbs.contains) } ?? question
    }

    /// The words without asides such as "actually", "never mind", "can you" or "now", wherever they are; a line of nothing
    /// else keeps them, so "okay" and "never mind" still get their small talk.
    private static func line(_ words: [String]) -> String {
        var words = Array(words.drop { filler.contains($0) })
        let phrased = words.joined(separator: " ").replacing(Pattern.aside, with: "")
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
        if let request = MediaRequest.parse(line) { return Self.doing(request.action) }
        let seconds = Self.duration(in: &line)
        if let match = line.wholeMatch(of: Pattern.turnPowerFirst) { return Self.doing(String(match.1), spoken(String(match.2)), value: nil, for: seconds) }
        if let match = line.wholeMatch(of: Pattern.turnPowerLast) { return Self.doing(String(match.2), spoken(String(match.1)), value: nil, for: seconds) }
        if seconds != nil, let match = line.wholeMatch(of: Pattern.runFor) { return Self.doing("on", spoken(String(match.1)), value: nil, for: seconds) }
        if let match = line.wholeMatch(of: Pattern.lockAction) { return Self.doing(String(match.1), spoken(String(match.2)), value: nil) }
        if let match = line.wholeMatch(of: Pattern.setTo), let value = Double(match.3) {
            let unit = match.4.map { $0.contains("degrees") ? "°" : "%" } ?? ""
            return "\(match.1 == "dim" ? "Dimming" : match.1 == "brighten" ? "Brightening" : "Setting") the \(Self.bare(String(match.2))) to \(Temperature.format(value))\(unit)…"
        }
        if let match = line.wholeMatch(of: Pattern.dimOrBrighten) { return "\(match.1 == "dim" ? "Dimming" : "Brightening") the \(Self.bare(String(match.2)))…" }
        if let match = line.wholeMatch(of: Pattern.runScene), let scene = scene(named: String(match.1)) { return "Running \(scene.name)…" }
        if let scene = scene(named: line), Search.terms(scene.name) == words { return "Running \(scene.name)…" }
        if words.contains(where: Set(["warmer", "cooler", "colder", "hotter", "heat", "ac", "thermostat", "temperature", "temp", "degrees"]).contains) {
            return line.firstMatch(of: Pattern.asking) == nil ? "Changing the temperature…" : "Checking the temperature…"
        }
        if let match = line.wholeMatch(of: Pattern.whichAreOn) { return "Checking the \(Self.bare(String(match.1)))…" }
        if let match = line.wholeMatch(of: Pattern.isItInState) { return "Checking the \(Self.bare(String(match.1)))…" }
        return nil
    }

    /// Takes "for 10 minutes", "for an hour" or "for half an hour" off the end of `line`, as seconds.
    private static func duration(in line: inout String) -> Int? {
        guard let match = line.wholeMatch(of: Pattern.forDuration),
              let seconds = seconds(match.2, match.3) else { return nil }
        line = String(match.1)
        return seconds
    }

    /// Takes "in 5 minutes", "after an hour" or "10 minutes from now" out of `line`, before or after the command, as seconds.
    private static func delay(in line: inout String) -> Int? {
        guard let match = line.firstMatch(of: Pattern.afterDelay),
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
        if line.isEmpty || line.wholeMatch(of: Pattern.greeting) != nil { return "Hi. What can I do?" }
        if line.wholeMatch(of: Pattern.thanks) != nil { return "You're welcome." }
        if line.wholeMatch(of: Pattern.acknowledged) != nil { return "Okay." }
        return nil
    }

    /// "I'm getting cold" offers to turn off a fan that is on, the last one talked about first, or else to raise the
    /// thermostat a degree; "I'm hot" mirrors it.
    private func comfort(_ line: String) -> String? {
        let feeling = /(?:^| )(?:i m|im|i am|i feel|feeling|getting|it s|its) (?:(?:getting|feeling|quite|so|really|very|a bit|a little|kind of|pretty|too|way too) )*(cold|chilly|freezing|hot|warm|boiling|roasting|sweating)(?: |$)/
        guard let match = line.firstMatch(of: feeling) else { return nil }
        let cold = ["cold", "chilly", "freezing"].contains(match.1)
        let devices = recentDevices + catalog.devices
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
        if line.wholeMatch(of: Pattern.agrees) != nil {
            let device = catalog.device(pending.device.id) ?? pending.device
            mentioned = [device]
            doing = Self.doing(pending.action, device.name, value: pending.value, from: [device])
            return outcome(await apply([device], pending.action, value: pending.value))
        }
        if line.wholeMatch(of: Pattern.refuses) != nil { return "Okay." }
        return nil
    }

    /// The answer to "which one": the pick carried out as first asked, or how it is when the question was about state;
    /// anything that picks none of them is a new question.
    private func settle(_ pending: Choice, _ question: String) async -> String? {
        guard let picked = AssistantCatalog.choose(question, from: pending.options) else { return nil }
        let catalog = catalog
        let devices = picked.map { catalog.device($0.id) ?? $0 }
        mentioned = devices
        let request = pending.request
        guard let action = request.action else {
            return devices.map { "\(Self.the($0).capitalizedFirst) is \(Self.condition($0))." }.joined(separator: " ")
        }
        if let delay = request.delay { return await schedule(devices, on: action == "on", after: delay) }
        if let media = MediaRequest.Action(rawValue: action) { return await playback(media, on: devices, value: request.value) }
        doing = Self.doing(action, ListFormatter.localizedString(byJoining: devices.map(\.name)), value: request.value, for: request.seconds, from: devices)
        return outcome(await apply(devices, action, value: request.value, for: request.seconds), for: request.seconds)
    }

    private func run(_ target: String, _ action: String, value: Double?, for seconds: Int? = nil) async -> [String]? {
        asking = Request(action: action, value: value, seconds: seconds)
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
        let thermostats = catalog.devices.filter { if case .thermostat(let e) = $0 { !e.fanModes.isEmpty } else { false } }
        let room = Search.terms(name).filter { !$0.hasPrefix("fan") }
        let inRoom = thermostats.filter { device in room.allSatisfy { (Search.terms(device.room ?? "") + Search.terms(device.name)).contains($0) } }
        return inRoom.isEmpty ? Array(thermostats.prefix(1)) : inRoom
    }

    private static func bare(_ target: String) -> String {
        target.replacing(Pattern.everythingIn, with: "")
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

    // MARK: Music

    private static func player(_ device: Device) -> Player? {
        if case .mediaPlayer(let player) = device, player.available, player.auxiliary != true { player } else { nil }
    }

    private static func doing(_ action: MediaRequest.Action) -> String {
        switch action {
        case .play: "Playing the music…"
        case .pause: "Pausing the music…"
        case .next: "Skipping ahead…"
        case .previous: "Going back a song…"
        case .louder: "Turning it up…"
        case .quieter: "Turning it down…"
        case .volume: "Setting the volume…"
        case .mute: "Muting…"
        case .unmute: "Unmuting…"
        }
    }

    /// The speakers a music request means: those it names, else what plays now (or what last played, to resume) or the
    /// one last talked about. Nil when it names something that is no speaker, unless `strict` is off, as for the model's
    /// loose names; a sentence when there is nothing to act on.
    private func playback(_ request: MediaRequest, strict: Bool = true) async -> String? {
        let players = catalog.devices.filter { Self.player($0) != nil }
        guard !players.isEmpty else { return nil }
        var chosen = request.target.isEmpty ? [] : match(Self.words(request.target), kinds: ["media_player"]).devices.filter { Self.player($0) != nil }
        if chosen.isEmpty, !request.target.isEmpty, strict { return nil }
        if chosen.isEmpty {
            let playing = players.filter { Self.player($0)?.playing == true }
            let known = recentDevices.filter { Self.player($0) != nil }
            if request.action == .play {
                let idle = players.filter { Self.player($0)?.playing == false && Self.player($0)?.media != nil }
                chosen = Array((known.filter { Self.player($0)?.playing == false } + idle.filter { Self.player($0)?.state == "paused" } + idle).prefix(1))
                guard !chosen.isEmpty else {
                    return playing.first.map { "\(Self.the($0).capitalizedFirst) is already playing." } ?? "There's nothing to resume. Pick something to play in Music."
                }
            } else {
                chosen = playing.isEmpty ? known : playing
                guard !chosen.isEmpty else { return "Nothing is playing right now." }
            }
        }
        mentioned += chosen.filter { !mentioned.contains($0) }
        return await playback(request.action, on: chosen, value: request.value)
    }

    private func playback(_ action: MediaRequest.Action, on devices: [Device], value: Double?) async -> String {
        doing = Self.doing(action)
        var lines: [String] = []
        for device in devices {
            guard let player = Self.player(device) else { continue }
            let can = player.can, volume = player.volume ?? 50
            let command: MediaCommand? = switch action {
            case .play: can.play || can.pause ? .play : nil
            case .pause: can.pause ? .pause : nil
            case .next: can.next ? .next : nil
            case .previous: can.previous ? .previous : nil
            case .volume: can.volume ? value.map { .volume(min(100, max(0, $0))) } : nil
            case .louder: can.volume ? .volume(min(100, volume + 10)) : nil
            case .quieter: can.volume ? .volume(max(0, volume - 10)) : nil
            case .mute, .unmute: can.mute ? .mute(action == .mute) : can.pause ? (action == .mute ? .pause : .play) : nil
            }
            let the = Self.the(device)
            guard let command else { lines.append("\(the.capitalizedFirst) can't do that."); continue }
            do {
                try await store.send(store.snapshot?.device(device.id) ?? device, .media(command))
            } catch {
                actions.append(.init(deviceId: device.id, name: device.name, summary: "Failed", ok: false))
                lines.append("\(the.capitalizedFirst) didn't respond.")
                continue
            }
            let now = store.snapshot?.device(device.id).flatMap(Self.player) ?? player.applying(command)
            let song = now.title.map { title in now.artist.map { "\(title) by \($0)" } ?? title }
            let (summary, line): (String, String) = switch command {
            case .play: ("Playing", song.map { "Playing \($0)." } ?? "Playing \(the).")
            case .pause: ("Paused", "Paused \(the).")
            case .next, .previous: (now.title ?? (command == .next ? "Next" : "Previous"), now.title != player.title ? song.map { "Now playing \($0)." } ?? "Done." : command == .next ? "Skipped ahead." : "Went back.")
            case .volume(let level): ("Volume \(Int(level.rounded()))%", "\(the.capitalizedFirst) is at \(Int(level.rounded()))% volume.")
            case .mute(let on): (on ? "Muted" : "Unmuted", "\(on ? "Muted" : "Unmuted") \(the).")
            default: ("Done", "Done.")
            }
            actions.append(.init(deviceId: device.id, name: device.name, summary: summary, ok: true))
            lines.append(line)
        }
        return lines.isEmpty ? "Nothing is playing right now." : lines.joined(separator: " ")
    }

    // MARK: Tools

    private static func kinds(_ action: String) -> Set<String> {
        switch action {
        case "lock", "unlock": ["lock"]
        case "open", "close": ["cover"]
        case "brightness": ["light"]
        case "temperature": ["thermostat"]
        case _ where MediaRequest.Action(rawValue: action) != nil: ["media_player"]
        default: ["light", "switch", "fan"]
        }
    }

    fileprivate func control(_ names: [String], _ action: String, value: Double?, for seconds: Int?, after delay: Int?) async -> String {
        if let media = MediaRequest.Action(rawValue: action) {
            if media == .volume, value == nil { return "Ask what volume, such as 40%." }
            return await playback(MediaRequest(action: media, target: Self.words(names.joined(separator: " ")).joined(separator: " "), value: value), strict: false)
                ?? "There are no speakers in this home."
        }
        asking = Request(action: action, value: value, seconds: seconds, delay: delay)
        let kinds = Self.kinds(action)
        var devices: [Device] = [], missing: [String] = []
        for name in names {
            let found = resolve(name, kinds: kinds)
            if found.isEmpty { missing.append(name) }
            devices += found
        }
        if let delay {
            guard ["on", "off"].contains(action) else { return "Only on or off can wait." }
            guard !devices.isEmpty else { return whichOne() ?? "No \(kinds.sorted().joined(separator: " or ")) matches \(names.joined(separator: ", "))." }
            return await schedule(devices, on: action == "on", after: min(12 * 3600, max(1, delay)))
        }
        if devices.isEmpty, action == "temperature", let thermostat = catalog.devices.first(where: { $0.kind == "thermostat" }) { devices = [thermostat] }
        if devices.isEmpty, seconds != nil { devices = names.flatMap { thermostatFans($0, action) } }
        let named = devices.isEmpty ? names : devices.map(\.name)
        doing = Self.doing(action, ListFormatter.localizedString(byJoining: named), value: value, for: seconds.map { min(12 * 3600, max(1, $0)) }, from: devices)
        guard !devices.isEmpty else { return whichOne() ?? "No \(kinds.sorted().joined(separator: " or ")) matches \(names.joined(separator: ", "))." }
        let lines = await apply(devices, action, value: value, for: seconds.map { min(12 * 3600, max(1, $0)) })
        return (lines + (missing.isEmpty ? [] : ["\(missing.joined(separator: ", ")) can't do that, so they didn't change."])).joined(separator: " ")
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
            do {
                try await timer(device, on: !on, after: seconds)
            } catch {
                actions.append(.init(deviceId: device.id, name: device.name, summary: "No timer", ok: false))
                lines.append(Self.noTimer(device, error))
                continue
            }
            let line = await send(device, command)
            guard actions.last?.deviceId == device.id, actions.last?.ok == true else { lines.append(line); continue }
            lines.append(line + " It turns \(on ? "off" : "on") in \(Self.words(seconds)).")
        }
        return lines
    }

    /// "In 5 minutes, turn off the fan": nothing changes now; the switch is left to a timer.
    private func later(_ line: String, after seconds: Int) async -> String {
        let parsed = line.wholeMatch(of: Pattern.turnPowerFirst).map { (String($0.1), String($0.2)) }
            ?? line.wholeMatch(of: Pattern.turnPowerLast).map { (String($0.2), String($0.1)) }
        guard let (action, target) = parsed else { return "I can only switch things on or off later." }
        asking = Request(action: action, delay: seconds)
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
                try await timer(device, on: on, after: seconds)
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
    private func timer(_ device: Device, on: Bool, after seconds: Int) async throws {
        if device.isHomeKit {
            try await HomeKitDevices.shared.switchLater(device, on: on, after: seconds)
        } else if store.isDemo {
            Task { [store] in
                try? await Task.sleep(for: .seconds(seconds))
                if let current = store.snapshot?.device(device.id) { try? await store.send(current, .power(on)) }
            }
        } else {
            try await store.perform("switchLater", .string(device.id), .bool(on), .number(Double(seconds)))
        }
    }

    private func scene(named name: String) -> HearthScene? {
        let folded = Search.terms(name)
        return store.snapshot?.scenes.first(where: { Search.terms($0.name) == folded })
            ?? store.snapshot?.scenes.first(where: { scene in Search.terms(scene.name).allSatisfy(folded.contains) })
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
        guard let filter, !Self.general(filter) else {
            doing = "Checking the home…"
            return overview()
        }
        doing = "Checking the \(Self.bare(filter.lowercased()))…"
        let devices = relevant(filter)
        guard !devices.isEmpty else { return "Nothing in the home matches \(filter). The home now:\n\(overview())" }
        return devices.prefix(24).map(Self.reading).joined(separator: "\n")
    }

    private func send(_ device: Device, _ command: DeviceCommand) async -> String {
        let confirm = UserDefaults.standard.object(forKey: Self.confirmKey) as? Bool ?? true
        if device.isSensitive(command), confirm || !device.isHomeKit && store.snapshot?.openMethod == "pin" {
            confirmations.append(Confirmation(device: device, command: command))
            return "Not done yet: the person must confirm below."
        }
        do {
            try await store.send(store.snapshot?.device(device.id) ?? device, command)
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
        var (found, loose) = match(terms, kinds: kinds)
        let named = terms.filter { $0 != "the" }
        if found.count > 1, named.count == 1, case let known = found.filter({ device in device.kind == named[0] && recent.contains { $0.id == device.id } }), !known.isEmpty { found = known }
        if found.count > 1, loose, Self.singular(terms) {
            if AssistantCatalog.labels(found) == nil { found = [found[0]] } else { unsure = found; return [] }
        }
        mentioned += found.filter { !mentioned.contains($0) }
        return found
    }

    /// "The lamp" rather than "the lamps" or "all the lamps": one device was meant.
    private static func singular(_ terms: [String]) -> Bool {
        !terms.contains { ["all", "every", "both", "everything", "each"].contains($0) || $0.count > 3 && $0.hasSuffix("s") && !$0.hasSuffix("ss") }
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

    /// The devices `terms` name, and whether they came from words that several devices share rather than a device's or room's whole name.
    private func match(_ terms: [String], kinds: Set<String>?) -> (devices: [Device], loose: Bool) {
        let catalog = catalog
        let devices = catalog.devices.filter { kinds?.contains($0.kind) ?? true }
        guard !terms.isEmpty else { return ([], false) }
        let names = Dictionary(devices.map { ($0.id, catalog.names($0).map(Self.words)) }, uniquingKeysWith: { first, _ in first })
        let exact = devices.filter { names[$0.id]?.contains(terms) == true }
        if !exact.isEmpty { return (exact, exact.count > 1) }
        let room = devices.filter { Self.words($0.room ?? "") == terms }
        if !room.isEmpty { return (room, false) }
        let mentioned = devices.filter { device in terms.contains { $0.hasPrefix(device.kind) } }
        let words = terms.filter { term in !["the", "all", "every", "in", "at", "of"].contains(term) && !devices.contains { term.hasPrefix($0.kind) } }
        guard !words.isEmpty else { return (mentioned, true) }
        let pool = mentioned.isEmpty ? devices : mentioned
        let named = pool.filter { device in words.allSatisfy(((names[device.id] ?? []).flatMap(\.self) + Self.words(device.room ?? "")).contains) }
        return named.isEmpty ? (closest(words, in: pool, names: names), false) : (named, true)
    }

    private static let ignored: Set<String> = ["the", "a", "an", "my", "our", "all", "every", "s", "please", "to", "of", "back"]

    /// The one device whose name and room best fit words misheard or misspelt, such as "Zane's standing thin"; none when
    /// nothing fits well enough, and none but `unsure` set when two fit about as well.
    private func closest(_ words: [String], in pool: [Device], names: [String: [[String]]]) -> [Device] {
        let query = words.filter { !Self.ignored.contains($0) }
        guard !query.isEmpty else { return [] }
        let scored = pool.map { device in
            let room = Self.words(device.room ?? "")
            let score = (names[device.id] ?? [Self.words(device.name)]).map { Self.fit(query, name: $0, room: room) }.max() ?? 0
            return (device: device, score: score)
        }
        .filter { $0.score >= 0.6 }
        .sorted { $0.score > $1.score }
        guard let best = scored.first else { return [] }
        let close = scored.filter { $0.score >= best.score - 0.1 }.map(\.device)
        if close.count > 1, !Self.singular(query) { return close }
        if close.count > 1, AssistantCatalog.labels(close) != nil { unsure = close; return [] }
        return [best.device]
    }

    private static func fit(_ query: [String], name words: [String], room: [String]) -> Double {
        let name = words.filter { !ignored.contains($0) }
        let known = name + room
        let best: [Double] = query.map { word in known.map { similarity(word, $0) }.max() ?? 0 }
        let hits = best.reduce(0, +) / Double(query.count)
        let covered = Double(name.filter { part in query.contains { similarity($0, part) > 0 } }.count) / Double(max(1, name.count))
        return hits * 0.9 + covered * 0.1
    }

    /// "Which one, Zain's desk fan or Zain's standing fan?" after a name that fit more than one device, which the next
    /// answer picks from.
    private func whichOne() -> String? {
        if pointless { return "Which device?" }
        guard unsure.count > 1, let labels = AssistantCatalog.labels(unsure), let last = labels.last else { return nil }
        choice = Choice(options: unsure, request: asking ?? Request())
        if labels.count > 4 { return "Which one? There are \(labels.count), such as \(labels.prefix(3).joined(separator: ", "))." }
        return "Which one, \(labels.dropLast().joined(separator: ", ")) or \(last)?"
    }

    /// How alike two folded words are, from 1 for the same word down to 0: a plural, one letter off, then the same sound.
    nonisolated static func similarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let shorter = min(a.count, b.count)
        guard shorter >= 3, a.allSatisfy(\.isLetter), b.allSatisfy(\.isLetter) else { return 0 }
        if abs(a.count - b.count) <= 2, a.hasPrefix(b) || b.hasPrefix(a) { return 0.9 }
        if shorter >= 4, oneEdit(Array(a), Array(b)) { return 0.8 }
        return sound(a) == sound(b) ? 0.7 : 0
    }

    nonisolated private static func oneEdit(_ a: [Character], _ b: [Character]) -> Bool {
        guard abs(a.count - b.count) <= 1 else { return false }
        guard let i = a.indices.first(where: { $0 >= b.count || a[$0] != b[$0] }) ?? (b.count > a.count ? a.count : nil) else { return true }
        if a.count == b.count { return a[(i + 1)...] == b[(i + 1)...] }
        return a.count > b.count ? a[(i + 1)...] == b[i...] : a[i...] == b[(i + 1)...]
    }

    /// Soundex, so "Zane" and "Zain" sound alike.
    nonisolated private static func sound(_ word: String) -> String {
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
    let description = "Switches, dims, locks, opens or closes devices, sets a thermostat, or plays, pauses, skips or sets the volume of music."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "Device names from the list, a room for all in it, or the person's own words when several could be meant; for music, the speaker or none")
        var devices: [String]
        @Guide(.anyOf(["on", "off", "brightness", "temperature", "lock", "unlock", "open", "close", "play", "pause", "next", "previous", "volume"]))
        var action: String
        @Guide(description: "Brightness or volume 0 to 100, or the target temperature")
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
    let description = "Says what devices are doing now: what is on, open or playing, temperatures, locks."
    let assistant: OnDeviceAssistant

    @Generable
    struct Arguments {
        @Guide(description: "A device, a room, or a kind such as temperature, lights, locks, doors or music; none for the whole home")
        var filter: String?
    }

    @concurrent func call(arguments: Arguments) async throws -> String {
        await assistant.state(arguments.filter)
    }
}

/// Built once: a regex literal is parsed again every time it is evaluated. A `Regex` is not `Sendable`, so these stay on the main actor.
@MainActor private enum Pattern {
    static let trailingQuestion = /[^.!?]*\?\s*$/
    static let claimsChange = /\b(?:i(?:['’]ve| have)? (?:just )?(?:turned|switched|locked|unlocked|opened|closed|dimmed|set|paused|resumed|started|stopped|skipped|ran)\b|done\b|(?:is|are) now\b)/
    static let claimsState = /\b(?:is|are|[’']s|[’']re) (?:still )?(?:on|off|open|closed|locked|unlocked|playing|paused)\b/
    static let putPowerFirst = /(?:turn|switch|put) (on|off) (.+)/
    static let putPowerLast = /(?:turn|switch|put) (.+?) (on|off)(?= |$)/
    static let declines = /\b(?:i can[’']?t|i cannot|i[’']?m (?:not able|unable)|i am (?:not able|unable)|i don[’']?t (?:know|have)|i[’']?m sorry|sorry)\b/
    static let turnOfTypo = #/^(turn|switch) of /#
    static let turnPowerFirst = /(?:turn|switch) (on|off) (.+)/
    static let turnPowerLast = /(?:turn|switch) (.+) (on|off)/
    static let runFor = /(?:run|start|keep) (.+?)(?: on| running)?/
    static let lockAction = /(lock|unlock|open|close) (.+)/
    static let setTo = /(set|dim|brighten) (.+) to (\d+(?:\.\d+)?)( ?%| percent| degrees)?/
    static let runScene = /(?:run|start|activate) (.+?)(?: scene)?/
    static let nudge = /(raise|lower|increase|decrease|turn up|turn down|bump up|bring down|drop) (.+?)(?: by (\d+(?:\.\d+)?|a|one|two|three|four|five)(?: degrees?)?)?/
    static let sentence = /[.!?;]+(?=\s|$)|\n/
    static let aside = /(?:^| )(?:never ?mind|go ahead and|can you|could you|would you)(?= |$)/
    static let dimOrBrighten = /(dim|brighten) (.+)/
    static let asking = /^(?:what|whats|how|hows|is|are)\b/
    static let whichAreOn = /(?:are )?(?:any|which) (.+?) (?:are )?(?:on|open|unlocked)/
    static let isItInState = /(?:is|are) (.+?) (?:locked|unlocked|open|closed|on|off)/
    static let forDuration = /(.+?) for (\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty five|forty|sixty|ninety|half an?) (seconds?|secs?|minutes?|mins?|hours?|hrs?)/
    static let afterDelay = /(?:^| )(?:(?:in|after) (?:exactly |about |around |roughly |just )?(\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty five|forty|sixty|ninety|half an?) (seconds?|secs?|minutes?|mins?|hours?|hrs?)(?: from now)?|(\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty five|forty|sixty|ninety|half an?) (seconds?|secs?|minutes?|mins?|hours?|hrs?) from now)(?: and| then)?(?= |$)/
    static let greeting = /(?:hi|hello|hey|yo|good (?:morning|afternoon|evening))(?: there)?/
    static let thanks = /(?:thank you|thank u|thanks|thx|ty|cheers|ta)(?: (?:so much|very much|a lot|again|hearth))*(?: that s (?:all|it|everything)(?: for now)?)?/
    static let acknowledged = /(?:ok|okay|k|great|perfect|nice|cool|awesome|good|got it|sounds good|never ?mind|that s all|that s it)(?: thanks| thank you)?/
    static let agrees = /(?:yes|yeah|yep|yup|sure|ok|okay|please|do it|go ahead|sounds good|definitely|absolutely|alright|all right)(?: (?:yes|please|sure|thanks|thank you|do it|go ahead|that would be great))*/
    static let refuses = /(?:no|nope|nah|no thanks|no thank you|don t|leave it|it s fine|that s fine|never ?mind)/
    static let everythingIn = /^(?:(?:everything|every ?thing|all|anything)(?: that s on)? in )?(?:all |every )?(?:the |my |our )/
}
