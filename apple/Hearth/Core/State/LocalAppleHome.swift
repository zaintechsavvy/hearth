import CryptoKit
import Foundation

/// Read-only compatibility with the brief device-only release. Never publish
/// old drafts on launch. Retire each overlay after a successful shared save.
struct LocalAppleHome: Codable, Equatable {
    struct Slot: Codable, Equatable {
        var index: Int
        var tile: SavedTile
    }
    var pages: [String: [Slot]] = [:]
    var scenes: [HearthScene] = []

    static func containsReference(_ value: JSONValue) -> Bool {
        switch value {
        case .string(let s): s.localizedCaseInsensitiveContains("homekit:")
        case .object(let fields): fields.contains { containsReference(.string($0.key)) || containsReference($0.value) }
        case .array(let items): items.contains(where: containsReference)
        default: false
        }
    }

    static func isPrivate(_ tile: SavedTile) -> Bool {
        if let link = tile.link, containsReference(.string(link)) { return true }
        if let id = tile.when?.device?.id, Device.isHomeKit(id) { return true }
        return containsReference(.object(tile.options ?? [:])) || containsReference(.string(tile.id))
    }

    /// Keep only tiles that still point at an unsaved legacy scene.
    mutating func pendingLayout(_ layout: [SavedTile], page: String) -> [SavedTile] {
        let drafts = Set(scenes.map { "scene:" + $0.id })
        var slots: [Slot] = [], share: [SavedTile] = []
        for (index, tile) in layout.enumerated() {
            if let link = tile.link, drafts.contains(link) { slots.append(Slot(index: index, tile: tile)) }
            else { share.append(tile) }
        }
        pages[page] = slots.isEmpty ? nil : slots
        return share
    }

    func merged(_ layout: [SavedTile], page: String) -> [SavedTile] {
        guard let slots = pages[page] else { return layout }
        let ids = Set(slots.map { $0.tile.id })
        var result = layout.filter { !ids.contains($0.id) }
        for slot in slots {
            result.insert(slot.tile, at: max(0, min(slot.index, result.count)))
        }
        return result
    }

    func applying(to home: HomeSnapshot) -> HomeSnapshot {
        var result = home
        for index in result.pages.indices {
            let page = home.pages[index]
            result.pages[index].layout = merged(page.layout, page: page.id)
        }
        result.scenes.append(contentsOf: scenes)
        return result
    }

    static func file(scope: String) -> URL {
        let key = SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
        return URL.applicationSupportDirectory.appending(path: "DeviceOnlyAppleHome", directoryHint: .isDirectory)
            .appending(path: key + ".json")
    }

    func write(to url: URL) throws {
        try Self.writeData(JSONEncoder().encode(self), to: url)
    }

    // Older builds kept accessory names and ID matches in backed-up defaults.
    // Migrate once, then use only our private, backup-excluded directory.
    static func preference<T: Codable>(_ key: String, fallback: T) -> T {
        let url = file(scope: "preference/" + key)
        if let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(T.self, from: data) {
            return value
        }
        guard let previous = UserDefaults.standard.object(forKey: key) as? T else { return fallback }
        setPreference(previous, key: key)
        return previous
    }

    static func setPreference(_ value: some Encodable, key: String) {
        do {
            try writeData(JSONEncoder().encode(value), to: file(scope: "preference/" + key))
            UserDefaults.standard.removeObject(forKey: key)
        } catch { return }
    }

    private static func writeData(_ data: Data, to url: URL) throws {
        var directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
