import Foundation

/// The household item shapes from `items.ts`, with the schedule maths from `schedules.ts` and `packages.ts`.
struct Bin: Codable, Hashable, Sendable {
    var name: String
    var color: String
    var icon: String
    var weekday: Int
    var every: Int
    var start: String
}

struct Medication: Codable, Hashable, Sendable {
    var name: String
    var dose: String
    var person: String
    var times: [String]
    var weekdays: [Int]
    var color: String
    var supply: Int?
    var taken: [String: String]
}

struct Countdown: Codable, Hashable, Sendable {
    var title: String
    var date: String
    var emoji: String
    var color: String
    var yearly: Bool
}

struct Note: Codable, Hashable, Sendable {
    var text: String
    var color: String
    var author: String
}

struct GuestWifi: Codable, Hashable, Sendable {
    var ssid: String
    var password: String
    var security: String
    var hidden: Bool
}

struct HouseTimer: Codable, Hashable, Sendable {
    var label: String
    var durationMs: Int
    var endsAt: String?
    var remainingMs: Int
}

struct Plant: Codable, Hashable, Sendable {
    var name: String
    var emoji: String
    var everyDays: Int
    var lastWatered: String
    var place: String
}

struct Parcel: Codable, Hashable, Sendable {
    struct Track: Codable, Hashable, Sendable {
        var status: String
        var info: String
        var location: String
        var at: String?
    }

    var name: String
    var from: String
    var carrier: String
    var tracking: String
    var expected: String?
    var status: String
    var deliveredAt: String?
    var collectedAt: String?
    var track: Track?
}

struct Appliance: Codable, Hashable, Sendable {
    var name: String
    var type: String
    var sensorId: String
    var threshold: Double
    var emptiedAt: String?
}

enum Day {
    static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func noon(_ key: String) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }

    static func between(_ from: Date, _ to: Date) -> Int {
        Int((noon(key(to)).timeIntervalSince(noon(key(from))) / 86_400).rounded())
    }

    static func at(_ key: String, _ time: String) -> Date {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: parts.first ?? 0, minute: parts.last ?? 0, second: 0, of: noon(key)) ?? noon(key)
    }

    static func clock(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
}

extension Bin {
    static let symbols = ["trash": "trash", "recycle": "arrow.3.trianglepath", "leaf": "leaf", "package": "shippingbox", "wine": "wineglass", "tree": "tree"]
    var symbol: String { Self.symbols[icon] ?? "trash" }

    func nextPickup(_ now: Date) -> String {
        let start = Day.noon(self.start), today = Day.noon(Day.key(now))
        let weekday = { (date: Date) in Calendar.current.component(.weekday, from: date) - 1 }
        let anchor = start.addingTimeInterval(Double((self.weekday - weekday(start) + 7) % 7) * 86_400)
        var candidate = today.addingTimeInterval(Double((self.weekday - weekday(today) + 7) % 7) * 86_400)
        for _ in 0..<8 {
            let weeks = Int((candidate.timeIntervalSince(anchor) / (7 * 86_400)).rounded())
            if ((weeks % every) + every) % every == 0 { break }
            candidate = candidate.addingTimeInterval(7 * 86_400)
        }
        return Day.key(candidate)
    }

    static func words(_ days: Int, _ now: Date) -> String {
        if days == 0 { return "Today" }
        if days == 1 { return Calendar.current.component(.hour, from: now) >= 17 ? "Put out tonight" : "Tomorrow" }
        return "In \(days) days"
    }
}

struct Dose: Hashable {
    enum State: Int { case missed, due, upcoming, taken }
    var key: String
    var at: Date
    var state: State
    var takenAt: String?
}

extension Medication {
    func slots(_ now: Date, since: String?) -> [Dose] {
        let weekday = Calendar.current.component(.weekday, from: now) - 1
        if !weekdays.isEmpty, !weekdays.contains(weekday) { return [] }
        let today = Day.key(now), added = since.flatMap(ISO8601.parse) ?? .distantPast
        return times.sorted().compactMap { time in
            let key = "\(today) \(time)", at = Day.at(today, time)
            guard at.addingTimeInterval(3600) >= added || taken[key] != nil else { return nil }
            let takenAt = taken[key]
            let state: Dose.State = takenAt != nil ? .taken : now > at.addingTimeInterval(3600) ? .missed : now >= at.addingTimeInterval(-1800) ? .due : .upcoming
            return Dose(key: key, at: at, state: state, takenAt: takenAt)
        }
    }

    var daysOfSupply: Int? {
        supply.map { Int((Double($0) / (Double(times.count * (weekdays.isEmpty ? 7 : weekdays.count)) / 7)).rounded(.down)) }
    }
}

extension Countdown {
    func days(_ now: Date) -> (days: Int, date: Date) {
        var target = Day.noon(date)
        if yearly {
            let calendar = Calendar.current
            var parts = calendar.dateComponents([.month, .day, .hour], from: target)
            parts.year = calendar.component(.year, from: now)
            target = calendar.date(from: parts) ?? target
            if Day.between(now, target) < 0 { parts.year = (parts.year ?? 0) + 1; target = calendar.date(from: parts) ?? target }
        }
        return (Day.between(now, target), target)
    }
}

extension Plant {
    func thirst(_ now: Date) -> (left: Int, level: Double) {
        let since = Day.between(ISO8601.parse(lastWatered) ?? now, now)
        return (everyDays - since, max(-0.5, min(1, 1 - Double(since) / Double(everyDays))))
    }

    static func words(_ left: Int) -> String {
        if left > 1 { return "Water in \(left) days" }
        if left == 1 { return "Water tomorrow" }
        if left == 0 { return "Water today" }
        return "Thirsty, \(-left) \(left == -1 ? "day" : "days") late"
    }
}

extension HouseTimer {
    func remaining(_ now: Date) -> Double {
        endsAt.flatMap(ISO8601.parse).map { max(0, $0.timeIntervalSince(now) * 1000) } ?? Double(remainingMs)
    }

    func applying(_ control: JSONValue, now: Date = Date()) -> HouseTimer {
        let left = remaining(now)
        var next = self
        switch control["action"]?.string {
        case "start": next.endsAt = ISO8601.string(now.addingTimeInterval((left > 0 ? left : Double(durationMs)) / 1000))
        case "pause": next.endsAt = nil; next.remainingMs = Int(left)
        case "reset": next.endsAt = nil; next.remainingMs = durationMs
        case "restart": next.endsAt = ISO8601.string(now.addingTimeInterval(Double(durationMs) / 1000)); next.remainingMs = durationMs
        case "add":
            let remaining = max(1000, left + (control["ms"]?.number ?? 0))
            if endsAt != nil { next.endsAt = ISO8601.string(now.addingTimeInterval(remaining / 1000)) } else { next.remainingMs = Int(remaining) }
        default: break
        }
        return next
    }

    static func quick(_ minutes: Double, label: String? = nil) -> HouseTimer {
        let ms = Int(minutes * 60_000)
        return HouseTimer(label: label ?? "\(Int(minutes)) min", durationMs: ms, endsAt: ISO8601.string(Date().addingTimeInterval(Double(ms) / 1000)), remainingMs: ms)
    }

    static func clock(_ ms: Double) -> String {
        let total = Int((ms / 1000).rounded(.up)), hours = total / 3600, minutes = total % 3600 / 60, seconds = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, seconds) : String(format: "%d:%02d", minutes, seconds)
    }

    static func spoken(_ ms: Double) -> String {
        let hours = Int(ms) / 3_600_000, minutes = Int(ms) % 3_600_000 / 60_000, seconds = Int((ms.truncatingRemainder(dividingBy: 60_000) / 1000).rounded())
        return [hours > 0 ? "\(hours) hr" : nil, minutes > 0 ? "\(minutes) min" : nil, hours == 0 && minutes == 0 ? "\(seconds) sec" : nil].compactMap(\.self).joined(separator: " ")
    }

    static let colors = ["#f59e0b", "#3b82f6", "#ec4899", "#10b981", "#8b5cf6", "#ef4444"]
}

extension Parcel {
    static let carriers = ["amazon": "Amazon", "canada-post": "Canada Post", "purolator": "Purolator", "ups": "UPS", "fedex": "FedEx", "usps": "USPS", "dhl": "DHL", "other": "Other"]
    static let carrierOrder = ["amazon", "canada-post", "purolator", "ups", "fedex", "usps", "dhl", "other"]
    enum Mood: Int { case collect, today, late, soon, coming, collected }

    var source: String {
        let carrier = carrier == "other" ? "" : Self.carriers[carrier] ?? ""
        if from.isEmpty { return carrier }
        return !carrier.isEmpty && carrier.lowercased() != from.trimmingCharacters(in: .whitespaces).lowercased() ? "\(from) via \(carrier)" : from
    }

    func mood(_ now: Date) -> (mood: Mood, words: String) {
        if status == "collected" { return (.collected, "Collected") }
        if status == "delivered" {
            let earlier = deliveredAt.flatMap(ISO8601.parse).map { Day.key($0) != Day.key(now) } ?? false
            return (.collect, earlier ? "Delivered, waiting to be collected" : "Delivered, collect it")
        }
        guard let expected else { return (.coming, "On the way") }
        let days = Day.between(now, Day.noon(expected))
        if days < 0 { return (.late, "Running late, due \(Self.dayWords(expected, now))") }
        if days == 0 { return (.today, "Arriving today") }
        if days == 1 { return (.soon, "Arriving tomorrow") }
        return (.coming, "Arriving \(Self.dayWords(expected, now))")
    }

    private static func dayWords(_ day: String, _ now: Date) -> String {
        let date = Day.noon(day), days = Day.between(now, date)
        return days > 1 && days < 7 ? date.formatted(.dateTime.weekday(.wide)) : date.formatted(.dateTime.month(.abbreviated).day())
    }

    var trackingURL: URL? {
        let number = tracking.replacingOccurrences(of: " ", with: "").addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        guard !number.isEmpty else { return nil }
        let base = [
            "amazon": "https://track.amazon.com/tracking/", "canada-post": "https://www.canadapost-postescanada.ca/track-reperage/en#/search?searchFor=",
            "purolator": "https://www.purolator.com/en/shipping/tracker?pin=", "ups": "https://www.ups.com/track?tracknum=", "fedex": "https://www.fedex.com/fedextrack/?trknbr=",
            "usps": "https://tools.usps.com/go/TrackConfirmAction?tLabels=", "dhl": "https://www.dhl.com/global-en/home/tracking/tracking-express.html?tracking-id=",
        ][carrier] ?? "https://t.17track.net/en#nums="
        return URL(string: base + number)
    }

    static func detect(_ tracking: String) -> String? {
        let n = tracking.replacingOccurrences(of: " ", with: "").uppercased()
        let rules: [(String, String)] = [
            ("^TB[ACM]\\d{12}$", "amazon"), ("^1Z[0-9A-Z]{16}$", "ups"), ("^[A-Z]{2}\\d{9}CA$|^\\d{16}$", "canada-post"),
            ("^[A-Z]{2}\\d{9}US$|^9[2-5]\\d{20}$", "usps"), ("^(\\d{15}|\\d{20})$", "fedex"), ("^\\d{10}$", "dhl"),
        ]
        return n.isEmpty ? nil : rules.first { n.range(of: $0.0, options: .regularExpression) != nil }?.1
    }
}

extension [WidgetItem] {
    func decoded<T: Decodable>(_ kind: String, as type: T.Type) -> [(item: WidgetItem, data: T)] {
        of(kind).compactMap { item in item.decoded(T.self).map { (item, $0) } }
    }
}
