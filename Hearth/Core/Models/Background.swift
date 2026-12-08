import Foundation

/// The background as the web app saves it; `wallpaper` is a preset, `gradient`, or `photo`.
struct SyncedBackground: Codable, Hashable, Sendable {
    struct Gradient: Codable, Hashable, Sendable {
        var colors: [String]
        var dimAtNight: Bool
        var night: [String]?
    }

    struct Photo: Codable, Hashable, Sendable {
        var id: String
        var blur: Double
        var dim: Double
    }

    var wallpaper: String
    var gradient: Gradient?
    var photo: Photo?

    static let demo = SyncedBackground(wallpaper: "gradient", gradient: Gradient(colors: ["#0f2a5c", "#7fb2f0"], dimAtNight: true, night: ["#081733", "#2d4a73"]), photo: nil)
    static let studio = SyncedBackground(wallpaper: "studio", gradient: nil, photo: nil)
}
