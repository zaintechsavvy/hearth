import Foundation

struct Forecast: Codable, Hashable, Sendable {
    struct Now: Codable, Hashable, Sendable {
        var temperature, feelsLike, humidity, wind: Double
        var code: Int
        var day: Bool
        var time: String
    }

    struct Hour: Codable, Hashable, Sendable {
        var time: String
        var temperature: Double
        var code: Int
    }

    struct Day: Codable, Hashable, Sendable {
        var date: String
        var high, low: Double
        var code: Int
        var rain: Double?
    }

    var timezone: String
    var current: Now
    var hourly: [Hour]
    var daily: [Day]
}

struct PlaceChoice: Codable, Hashable, Sendable, Identifiable {
    var name: String
    var region: String
    var latitude: Double
    var longitude: Double

    var id: String { "\(latitude),\(longitude)" }
}

struct PlaceList: Codable, Sendable {
    var places: [PlaceChoice]
}

struct CalendarEvent: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var calendarId: String
    var title: String
    var start: String
    var end: String
    var allDay: Bool
    var location: String?
}

struct Agenda: Codable, Hashable, Sendable {
    struct Calendar: Codable, Hashable, Sendable {
        var id: String
        var name: String
        var color: String
    }

    struct Failure: Codable, Hashable, Sendable {
        var calendarId: String
        var message: String
    }

    var calendars: [Calendar]
    var events: [CalendarEvent]
    var errors: [Failure]
}

struct Reminder: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var title: String
    var dueAt: String?
    var doneAt: String?
}

struct Departure: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var stop: String
    var route: String
    var color: String?
    var headsign: String
    var at: String
    var live: Bool
    var delay: Double?
    var canceled: Bool
}

struct DepartureList: Codable, Sendable {
    var departures: [Departure]
}

struct StopChoice: Codable, Hashable, Sendable, Identifiable {
    var key: String
    var name: String
    var code: String?
    var distance: Double?
    var routes: [String]

    var id: String { key }
}

struct StopList: Codable, Sendable {
    var stops: [StopChoice]
    var near: Bool
}

/// Ports `weather-codes.ts`: WMO codes grouped by what the sky looks like.
enum Sky {
    static func kind(_ code: Int) -> String {
        switch code {
        case 0: "clear"
        case 1...2: "partly"
        case 3: "cloudy"
        case 45, 48: "fog"
        case 51...57: "drizzle"
        case 61...67, 80...82: "rain"
        case 71...77, 85, 86: "snow"
        default: "storm"
        }
    }

    static func words(_ code: Int, day: Bool = true) -> String {
        if code == 0 && !day { return "Clear night" }
        return ["clear": "Clear", "partly": "Partly cloudy", "cloudy": "Cloudy", "fog": "Fog", "drizzle": "Drizzle", "rain": "Rain", "snow": "Snow"][kind(code)] ?? "Thunderstorms"
    }

    static func symbol(_ code: Int, day: Bool = true) -> String {
        switch kind(code) {
        case "clear": day ? "sun.max.fill" : "moon.stars.fill"
        case "partly": day ? "cloud.sun.fill" : "cloud.moon.fill"
        case "cloudy": "cloud.fill"
        case "fog": "cloud.fog.fill"
        case "drizzle": "cloud.drizzle.fill"
        case "rain": "cloud.rain.fill"
        case "snow": "cloud.snow.fill"
        default: "cloud.bolt.rain.fill"
        }
    }

    /// The same sky as a line drawing, as the web's icons are.
    static func outline(_ code: Int, day: Bool = true) -> String {
        symbol(code, day: day).replacingOccurrences(of: ".fill", with: "")
    }
}

enum LocalDay {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let local: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter
    }()

    static func key(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ key: String) -> Date? { formatter.date(from: String(key.prefix(10))).map { $0.addingTimeInterval(12 * 3600) } }
    /// Open-Meteo's hours are local wall times without an offset, such as `2026-12-08T15:00`.
    static func wall(_ text: String) -> Date? { local.date(from: String(text.prefix(16))) }
}
