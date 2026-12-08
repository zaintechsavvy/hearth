import Foundation

struct TileSize: Codable, Hashable, Sendable, CustomStringConvertible {
    var columns: Int
    var rows: Int

    init(_ columns: Int, _ rows: Int) {
        self.columns = columns
        self.rows = rows
    }

    init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        let parts = text.split(separator: "x").compactMap { Int($0) }
        guard parts.count == 2 else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad tile size \(text)")) }
        self.init(parts[0], parts[1])
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    var description: String { "\(columns)x\(rows)" }
}

struct Cell: Codable, Hashable, Sendable {
    var column: Int
    var row: Int
}

struct TileOptions: Codable, Hashable, Sendable {
    var hideRoom: Bool?
    var hideStatus: Bool?
    var glow: Bool?
    var hold: String?
    var variant: String?
    var place: WeatherPlace?, units: String?, calendars: [String]?, itemId: String?, price: Double?, speakers: [String]?, presets: [TimerPreset]?, stops: [TransitStop]?
}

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

/// A tile as saved. Entries from before tiles had their own kind are `{ id: <device id>, size, hidden? }`.
struct SavedTile: Codable, Hashable, Sendable {
    var id: String
    var kind: String?
    var link: String?
    var size: TileSize
    var icon: String?
    var color: String?
    var label: String?
    var hidden: Bool?
    var options: TileOptions?
    var at: [String: Cell]?
}

/// A tile ready to draw: its kind is known and its size is one that kind can be.
struct Tile: Hashable, Sendable, Identifiable {
    var id: String
    var kind: String
    var link: String?
    var size: TileSize
    var icon: String?
    var color: String?
    var label: String?
    var options: TileOptions
    var at: [String: Cell]
}

enum DashboardLayout {
    private static let switchable: Set<String> = ["1x1", "2x1"]
    private static let levelled: Set<String> = ["1x1", "2x1", "1x2", "2x2"]
    private static let shownAs: Set<String> = ["light", "switch", "fan"]

    /// Mirrors `SIZE_OPTIONS`; kinds not listed keep whatever size they were saved at.
    static let sizes: [String: Set<String>] = [
        "light": levelled, "fan": levelled, "cover": levelled, "lock": levelled, "switch": switchable,
        "binary_sensor": switchable, "event": switchable, "scene": switchable, "person": switchable,
        "leak": ["1x1", "2x1", "2x2"], "sensor": ["1x1", "2x1", "2x2", "4x2"],
        "thermostat": ["2x2", "3x3", "4x2", "4x3"], "activity": ["2x2", "2x3", "4x2"],
        "vacuum": ["2x1", "2x2"], "alarm": ["2x1", "2x2", "2x3"], "todo": ["2x2", "2x3", "2x4"], "weather": ["2x1", "2x2", "4x2"],
        "calendar": ["2x2", "2x3", "2x4", "4x2"], "reminders": ["2x2", "2x3", "2x4"], "clock": ["2x1", "2x2"], "bins": ["2x1", "4x1", "2x2"],
        "medications": ["2x2", "2x3", "4x2"], "countdown": ["2x1", "2x2"], "notes": ["2x2", "2x3", "4x2", "4x3"], "wifi": ["2x1", "2x2"],
        "timers": ["2x1", "2x2", "4x2"], "plants": ["2x2", "2x3", "4x2"], "packages": ["2x2", "2x3", "4x2"], "energy": ["2x2", "4x2"],
        "people": ["2x1", "2x2", "4x1"], "appliances": ["2x1", "2x2", "4x1"], "announce": ["2x2", "4x2"], "departures": ["2x2", "2x3", "4x2"],
    ]

    static func defaultSize(_ kind: String, adjustable: Bool) -> TileSize {
        switch kind {
        case "thermostat": TileSize(3, 3)
        case "camera": TileSize(4, 3)
        case "lock", "event", "scene", "weather", "clock", "vacuum", "alarm", "people", "appliances", "countdown", "timers", "wifi", "leak": TileSize(2, 1)
        case "calendar", "reminders", "todo": TileSize(2, 3)
        case "bins", "media_player": TileSize(4, 1)
        case "energy", "announce", "departures", "activity", "medications", "notes", "plants", "packages": TileSize(2, 2)
        case "cover": adjustable ? TileSize(1, 2) : TileSize(2, 1)
        case "switch", "sensor", "binary_sensor": TileSize(1, 1)
        default: adjustable ? TileSize(1, 2) : TileSize(1, 1)
        }
    }

    /// Ports `resolveLayout`: keeps order, follows a device between the on/off kinds, and never adds a tile.
    static func resolve(_ saved: [SavedTile], devices: [Device]) -> [Tile] {
        let byId = Dictionary(devices.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        return saved.compactMap { entry in
            guard seen.insert(entry.id).inserted else { return nil }
            var kind = entry.kind, link = entry.link
            if kind == nil {
                guard let device = byId[entry.id], entry.hidden != true else { return nil }
                kind = device.kind
                link = entry.id
            }
            guard var resolved = kind else { return nil }
            let device = link.flatMap { byId[$0] }
            if let device, device.kind != resolved, shownAs.contains(device.kind), shownAs.contains(resolved) { resolved = device.kind }
            var size = entry.size
            if let allowed = sizes[resolved], !allowed.contains(size.description) { size = defaultSize(resolved, adjustable: device?.hasLevel ?? false) }
            return Tile(id: entry.id, kind: resolved, link: link, size: size, icon: entry.icon, color: entry.color, label: entry.label, options: entry.options ?? TileOptions(), at: entry.at ?? [:])
        }
    }
}

/// Ports `arrange` from `placement.ts`: tiles keep the cell they were put in, and the rest fill the first gap that fits.
enum Placement {
    private struct Board {
        let columns: Int
        var taken: [[Bool]] = []

        func fits(_ cell: Cell, _ span: TileSize) -> Bool {
            guard cell.column >= 0, cell.row >= 0, cell.column + span.columns <= columns else { return false }
            for row in cell.row..<(cell.row + span.rows) where row < taken.count {
                for column in cell.column..<(cell.column + span.columns) where taken[row][column] { return false }
            }
            return true
        }

        mutating func take(_ cell: Cell, _ span: TileSize) {
            while taken.count < cell.row + span.rows { taken.append(Array(repeating: false, count: columns)) }
            for row in cell.row..<(cell.row + span.rows) {
                for column in cell.column..<(cell.column + span.columns) { taken[row][column] = true }
            }
        }

        func first(_ span: TileSize) -> Cell {
            var row = 0
            while true {
                for column in 0...(columns - span.columns) where fits(Cell(column: column, row: row), span) { return Cell(column: column, row: row) }
                row += 1
            }
        }
    }

    static func within(_ span: TileSize, _ columns: Int) -> TileSize { TileSize(min(span.columns, columns), span.rows) }

    static func arrange(_ tiles: [Tile], columns: Int, placed: Bool) -> [String: Cell] {
        var board = Board(columns: columns)
        var cells: [String: Cell] = [:]
        if placed {
            for tile in tiles {
                let span = within(tile.size, columns)
                if let cell = tile.at[String(columns)], board.fits(cell, span) {
                    board.take(cell, span)
                    cells[tile.id] = cell
                }
            }
        }
        for tile in tiles where cells[tile.id] == nil {
            let span = within(tile.size, columns)
            let cell = board.first(span)
            board.take(cell, span)
            cells[tile.id] = cell
        }
        return cells
    }
}
