import Foundation

/// How Activity tells a stretch of one person changing one device: a level set in steps reads "was set from 20° to
/// 25.5°", and changes that undo each other read "unlocked and locked" or "opened and closed twice". A run is that
/// device's changes by the same hand and the same way, each within `window` of the last, with no other change to it
/// between. Lines the server already folded are unfolded first, so grouping twice changes nothing.
enum ActivityGrouping {
    static let window: TimeInterval = 10 * 60

    private struct Action {
        let what: String
        let lead: String
        let word: String
    }

    private static let pairs: [(Action, Action)] = [
        (Action(what: "turned on", lead: "turned ", word: "on"), Action(what: "turned off", lead: "turned ", word: "off")),
        (Action(what: "opened", lead: "", word: "opened"), Action(what: "closed", lead: "", word: "closed")),
        (Action(what: "unlocked", lead: "", word: "unlocked"), Action(what: "locked", lead: "", word: "locked")),
        (Action(what: "was armed", lead: "was ", word: "armed"), Action(what: "was disarmed", lead: "was ", word: "disarmed")),
    ]

    private enum Kind: Equatable {
        case level(unit: String)
        case pair(Int)
    }

    /// Newest first, with each run folded into one line whose `group` lists its steps, newest first.
    static func group(_ entries: [ActivityEntry]) -> [ActivityEntry] {
        var seen = Set<String>()
        let lines = entries.flatMap { $0.group?.isEmpty == false ? $0.group! : [$0] }
            .filter { seen.insert($0.id).inserted }
            .enumerated().map { (date: $0.element.date, offset: $0.offset, line: $0.element) }
            .sorted { ($0.date, $0.offset) < ($1.date, $1.offset) }

        var runs: [[ActivityEntry]] = []
        var ends: [Date] = []
        var open: [String: Int] = [:]
        var levels: [String: Double] = [:]
        var starts: [Int: Double] = [:]
        for (date, _, line) in lines {
            guard let key = key(line) else { runs.append([line]); ends.append(date); continue }
            let kind = kind(line.what)
            if let index = open[key], let kind, let last = runs[index].last, Self.kind(last.what) == kind,
               last.by == line.by, last.via == line.via, last.source == line.source, date.timeIntervalSince(ends[index]) <= window {
                runs[index].append(line)
                ends[index] = date
            } else {
                runs.append([line])
                ends.append(date)
                open[key] = runs.count - 1
                if case .level? = kind, let known = levels[key] { starts[runs.count - 1] = known }
            }
            if case .level? = kind, let value = level(line.what)?.value { levels[key] = value }
        }
        return runs.enumerated().map { index, run in (fold(run, start: starts[index]), ends[index]) }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    private static func key(_ line: ActivityEntry) -> String? {
        line.deviceIds?.joined(separator: "|") ?? line.deviceId
    }

    private static func kind(_ what: String) -> Kind? {
        if let level = level(what) { return .level(unit: level.unit) }
        return pairs.firstIndex { $0.0.what == what || $0.1.what == what }.map(Kind.pair)
    }

    private static func level(_ what: String) -> (value: Double, text: String, unit: String)? {
        guard let match = what.wholeMatch(of: #/(?:was )?(?:set|dimmed) to (-?\d+(?:\.\d+)?)(°\w*|%)/#), let value = Double(match.1) else { return nil }
        return (value, String(match.1), String(match.2))
    }

    private static func fold(_ run: [ActivityEntry], start: Double?) -> ActivityEntry {
        guard run.count > 1, let latest = run.last, let kind = kind(latest.what) else { return run[0] }
        var line = latest
        line.id = "run:\(run[0].id)"
        line.group = run.reversed()
        line.tone = run.contains { $0.tone == "alert" } ? "alert" : run.contains { $0.tone == "warning" } ? "warning" : latest.tone
        switch kind {
        case .level(let unit): line.what = levels(run.compactMap { level($0.what) }, start: start, unit: unit)
        case .pair(let index): line.what = backAndForth(run.map(\.what), pairs[index])
        }
        return line
    }

    /// "was set from 20° to 25.5°", from the level before the run when an earlier line says it, otherwise one even step
    /// back from a run of three or more even steps, otherwise the first step.
    private static func levels(_ steps: [(value: Double, text: String, unit: String)], start: Double?, unit: String) -> String {
        let values = steps.map(\.value), step = values[1] - values[0]
        let even = values.count >= 3 && step != 0 && zip(values, values.dropFirst()).allSatisfy { abs($1 - $0 - step) < 1e-9 }
        let from = start ?? (even ? values[0] - step : values[0])
        let last = steps[steps.count - 1]
        let mark = unit == "%" ? "%" : "°"
        if abs(from - last.value) < 1e-9 { return "was adjusted, back to \(last.text)\(unit)" }
        return "was set from \(number(from))\(mark) to \(last.text)\(unit)"
    }

    /// "unlocked and locked", "opened and closed twice", "turned on, off, and on again".
    private static func backAndForth(_ whats: [String], _ pair: (Action, Action)) -> String {
        let flips = whats.enumerated().filter { $0.offset == 0 || whats[$0.offset - 1] != $0.element }.map(\.element)
        guard flips.count > 1 else { return "\(whats[0]) \(times(whats.count))" }
        let (first, second) = flips[0] == pair.0.what ? pair : (pair.1, pair.0)
        let both = "\(first.lead)\(first.word) and \(second.word)", cycles = flips.count / 2
        if flips.count.isMultiple(of: 2) { return cycles == 1 ? both : "\(both) \(times(cycles))" }
        return cycles == 1 ? "\(first.lead)\(first.word), \(second.word), and \(first.word) again" : "\(both) \(times(cycles)), then \(first.word) again"
    }

    private static func times(_ count: Int) -> String { count == 2 ? "twice" : "\(count) times" }

    private static func number(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }
}
