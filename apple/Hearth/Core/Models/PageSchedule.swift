import Foundation

/// A page this screen switches to while a daily window lasts, such as Night from 22:00 to 07:00. Kept on the device, as on the web.
struct PageRule: Codable, Hashable, Sendable, Identifiable {
    var id = UUID().uuidString
    var pageId: String
    /// HH:MM; a window may run past midnight.
    var from: String
    var to: String
}

enum PageSchedule {
    static let key = "pageSchedule"

    static var rules: [PageRule] {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([PageRule].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    private static func minutes(_ time: String) -> Int {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }

    static func holds(_ rule: PageRule, at date: Date) -> Bool {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0), start = minutes(rule.from), end = minutes(rule.to)
        return start == end ? false : start < end ? now >= start && now < end : now >= start || now < end
    }

    /// The first rule whose window holds now and whose page still exists.
    static func active(pages: [String], at date: Date = Date()) -> PageRule? {
        rules.first { pages.contains($0.pageId) && holds($0, at: date) }
    }
}
