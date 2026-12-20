import Foundation

/// The background as the web app saves it; `wallpaper` is a preset such as `lake`, `gradient`, or `photo`.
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

    /// Shown until a person picks one: a deep, even blue that Liquid Glass reads clearly over, without a photo's banding.
    static let standard = SyncedBackground(wallpaper: "nightfall", gradient: nil, photo: nil)
}
