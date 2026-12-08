import Foundation

struct WeatherPlace: Codable, Hashable, Sendable {
    var name: String
    var latitude: Double
    var longitude: Double
}

struct TimerPreset: Codable, Hashable, Sendable {
    var label: String
    var minutes: Double
}

struct TransitStop: Codable, Hashable, Sendable {
    var key: String
    var name: String
}

/// The widget tiles' own options, as `TileOptions` in `layout.ts` names them.
extension TileOptions {
    var place: WeatherPlace? { get { value("place") } set { set("place", newValue) } }
    var units: String? { get { text("units") } set { set("units", newValue) } }
    var calendars: [String]? { get { value("calendars") } set { set("calendars", newValue) } }
    var itemId: String? { get { text("itemId") } set { set("itemId", newValue) } }
    var price: Double? { get { number("price") } set { set("price", newValue) } }
    var speakers: [String]? { get { value("speakers") } set { set("speakers", newValue) } }
    var presets: [TimerPreset]? { get { value("presets") } set { set("presets", newValue) } }
    var stops: [TransitStop]? { get { value("stops") } set { set("stops", newValue) } }
}
