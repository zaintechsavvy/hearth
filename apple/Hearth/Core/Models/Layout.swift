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

/// The template picked for a tile on a phone, which leaves its size on a tablet and the web alone.
struct PhoneTemplate: Codable, Hashable, Sendable {
    var size: TileSize
    var variant: String?
}

/// When a tile shows: while a device is in a state, or past a number for `above` and `below`, and only on one kind of screen.
struct TileWhen: Codable, Hashable, Sendable {
    struct Rule: Codable, Hashable, Sendable {
        var id: String
        var state: String
        var value: Double?

        private enum CodingKeys: String, CodingKey { case id, state = "is", value }
    }

    var device: Rule?
    var screen: String?
}

struct Cell: Codable, Hashable, Sendable {
    var column: Int
    var row: Int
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
    var phone: PhoneTemplate?
    var when: TileWhen?
    var at: [String: Cell]?

    private enum Key: String, CodingKey { case id, kind, link, size, icon, color, label, hidden, options, phone, when, at }

    /// `link` is written even when null: the server's schema requires it on every tile.
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(kind, forKey: .kind)
        try c.encode(link, forKey: .link)
        try c.encode(size, forKey: .size)
        try c.encodeIfPresent(icon, forKey: .icon)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(label, forKey: .label)
        try c.encodeIfPresent(hidden, forKey: .hidden)
        if let options, !options.isEmpty { try c.encode(options, forKey: .options) }
        try c.encodeIfPresent(phone, forKey: .phone)
        try c.encodeIfPresent(when, forKey: .when)
        if let at, !at.isEmpty { try c.encode(at, forKey: .at) }
    }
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
    var phone: PhoneTemplate?
    var when: TileWhen?
    var at: [String: Cell]

    var saved: SavedTile {
        SavedTile(id: id, kind: kind, link: link, size: size, icon: icon, color: color, label: label, options: options, phone: phone, when: when, at: at)
    }

    /// The kind of device this tile keeps a spot for, while it is a template's placeholder.
    var slot: String? { TileSlot.kind(link) }

    static func new(kind: String, link: String?, size: TileSize) -> Tile {
        Tile(id: "tile-\(UUID().uuidString.lowercased())", kind: kind, link: link, size: size, options: [:], at: [:])
    }
}

/// A template's placeholder for a device it could not fill, saved as a tile linked to `slot:<kind>`.
enum TileSlot {
    private static let prefix = "slot:"

    static func kind(_ link: String?) -> String? {
        guard let link, link.hasPrefix(prefix) else { return nil }
        let kind = String(link.dropFirst(prefix.count))
        return kind.isEmpty ? nil : kind
    }
}

/// A starting layout filled with this home's devices, as the server's template picker builds it.
struct LayoutTemplate: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var description: String
    var tiles: [SavedTile]
    var usable: Bool
}

struct SizeOption: Hashable, Sendable {
    var size: TileSize
    var label: String
    var variant: String?
}

enum DashboardLayout {
    private static let shownAs: Set<String> = ["light", "switch", "fan"]

    private static func options(_ items: [(String, String)]) -> [SizeOption] {
        items.compactMap { size, label in
            let parts = size.split(separator: "x").compactMap { Int($0) }
            return parts.count == 2 ? SizeOption(size: TileSize(parts[0], parts[1]), label: label) : nil
        }
    }

    private static let switchable = options([("1x1", "Icon"), ("2x1", "Card")])
    private static let levelled = switchable + options([("1x2", "Slider"), ("2x2", "Large")])
    private static let tall = switchable + options([("1x2", "Tall"), ("2x2", "Large")])

    /// Ports `SIZE_OPTIONS`: the templates each kind of tile can take.
    static let sizeOptions: [String: [SizeOption]] = [
        "light": levelled, "fan": levelled, "cover": tall, "lock": tall, "switch": switchable, "binary_sensor": switchable,
        "event": switchable, "scene": switchable, "person": switchable,
        "leak": options([("1x1", "Icon"), ("2x1", "Card"), ("2x2", "Large")]),
        "sensor": switchable + options([("2x2", "Chart"), ("4x2", "Wide chart")]),
        "vacuum": options([("2x1", "Card"), ("2x2", "Large")]),
        "alarm": options([("2x1", "Card"), ("2x2", "Large"), ("2x3", "Keypad")]),
        "todo": options([("2x2", "Short list"), ("2x3", "List"), ("2x4", "Tall")]),
        "thermostat": options([("2x2", "Compact"), ("3x3", "Large"), ("4x2", "Wide"), ("4x3", "Wide large")]),
        "camera": options([("2x2", "Square"), ("3x3", "Medium"), ("4x2", "Wide"), ("4x3", "Large"), ("4x4", "Big")]),
        "media_player": options([("4x1", "Bar"), ("4x2", "Player"), ("2x2", "Album")])
            + [SizeOption(size: TileSize(4, 2), label: "Up next", variant: "upnext"), SizeOption(size: TileSize(4, 1), label: "Recent", variant: "recent")],
        "weather": options([("2x1", "Now"), ("2x2", "Today"), ("4x2", "Week")]),
        "calendar": options([("2x2", "Next up"), ("2x3", "Agenda"), ("2x4", "Tall"), ("4x2", "Wide")]),
        "reminders": options([("2x2", "Short list"), ("2x3", "List"), ("2x4", "Tall")]),
        "clock": options([("2x1", "Card"), ("2x2", "Large")]),
        "bins": options([("2x1", "Card"), ("4x1", "Wide"), ("2x2", "Large")]),
        "medications": options([("2x2", "Today"), ("2x3", "List"), ("4x2", "Wide")]),
        "countdown": options([("2x1", "Card"), ("2x2", "Large")]),
        "notes": options([("2x2", "Small board"), ("2x3", "Tall board"), ("4x2", "Wide board"), ("4x3", "Big board")]),
        "wifi": options([("2x1", "Card"), ("2x2", "With QR code")]),
        "timers": options([("2x1", "Card"), ("2x2", "Large"), ("4x2", "Wide")]),
        "plants": options([("2x2", "Small"), ("2x3", "Tall"), ("4x2", "Wide")]),
        "packages": options([("2x2", "Small"), ("2x3", "Tall"), ("4x2", "Wide")]),
        "energy": options([("2x2", "Today"), ("4x2", "With chart")]),
        "people": options([("2x1", "Card"), ("2x2", "Large"), ("4x1", "Wide")]),
        "activity": options([("2x2", "Card"), ("2x3", "Tall"), ("4x2", "Wide")]),
        "health": options([("2x2", "Card"), ("2x3", "Tall"), ("4x2", "Wide")]),
        "appliances": options([("2x1", "Card"), ("2x2", "Large"), ("4x1", "Wide")]),
        "announce": options([("2x2", "Card"), ("4x2", "Wide")]),
        "departures": options([("2x2", "Next few"), ("2x3", "List"), ("4x2", "Board")]),
    ]

    /// Ports `KIND_INFO`'s icon and colour for each kind, as tiles look before they link to anything.
    static let kindInfo: [String: (icon: String, color: String)] = [
        "light": ("lightbulb", "amber"), "switch": ("plug", "green"), "fan": ("fan", "teal"), "thermostat": ("thermometer", "orange"),
        "lock": ("lock", "blue"), "cover": ("garage", "graphite"), "binary_sensor": ("door-closed", "orange"), "leak": ("droplets", "blue"),
        "sensor": ("gauge", "teal"), "camera": ("camera", "graphite"), "event": ("bell-ring", "rose"), "scene": ("clapperboard", "violet"),
        "person": ("user", "blue"), "vacuum": ("circle-dot", "teal"), "alarm": ("siren", "rose"), "todo": ("shopping-cart", "green"),
        "media_player": ("music", "rose"), "energy": ("zap", "amber"), "people": ("users", "blue"), "activity": ("activity", "graphite"), "health": ("battery", "green"),
        "appliances": ("washing-machine", "blue"), "announce": ("megaphone", "violet"), "departures": ("bus", "green"), "weather": ("sun", "blue"),
        "calendar": ("calendar", "rose"), "reminders": ("list-checks", "amber"), "clock": ("clock", "graphite"), "bins": ("recycle", "green"),
        "medications": ("pill", "rose"), "countdown": ("hourglass", "violet"), "notes": ("sticky-note", "amber"), "wifi": ("wifi", "blue"),
        "timers": ("timer", "orange"), "plants": ("sprout", "green"), "packages": ("package", "amber"),
    ]

    /// Ports `KIND_INFO`'s names for the widgets, which link to nothing.
    static let widgets: [(kind: String, label: String, icon: String)] = [
        ("weather", "Weather", "sun"), ("calendar", "Calendar", "calendar"), ("reminders", "Reminders", "list-checks"), ("clock", "Clock", "clock"),
        ("activity", "Activity", "activity"), ("health", "Device health", "battery"), ("people", "Who's home", "users"), ("energy", "Energy", "zap"), ("bins", "Bins", "trash"),
        ("medications", "Medications", "pill"), ("countdown", "Countdown", "hourglass"), ("notes", "Notes", "sticky-note"), ("wifi", "Wi-Fi", "wifi"),
        ("timers", "Timers", "timer"), ("plants", "Plants", "sprout"), ("packages", "Packages", "package"), ("appliances", "Appliances", "washing-machine"),
        ("announce", "Announce", "megaphone"), ("departures", "Departures", "bus"),
    ]

    static func defaultSize(_ kind: String, adjustable: Bool) -> TileSize {
        switch kind {
        case "thermostat": TileSize(4, 2)
        case "camera": TileSize(4, 3)
        case "lock", "event", "scene", "weather", "clock", "vacuum", "alarm", "people", "appliances", "countdown", "timers", "wifi", "leak": TileSize(2, 1)
        case "calendar", "reminders", "todo": TileSize(2, 3)
        case "bins", "media_player": TileSize(4, 1)
        case "energy", "announce", "departures", "activity", "health", "medications", "notes", "plants", "packages": TileSize(2, 2)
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
            if kind == nil, let slot = TileSlot.kind(entry.link ?? entry.id) {
                kind = slot
                link = entry.link ?? entry.id
            } else if kind == nil {
                guard let device = byId[entry.id], entry.hidden != true else { return nil }
                kind = device.kind
                link = entry.id
            }
            guard var resolved = kind else { return nil }
            let device = link.flatMap { byId[$0] }
            if let device, device.kind != resolved, shownAs.contains(device.kind), shownAs.contains(resolved) { resolved = device.kind }
            var size = entry.size
            if let allowed = sizeOptions[resolved], !allowed.contains(where: { $0.size == size }) { size = defaultSize(resolved, adjustable: device?.hasLevel ?? false) }
            let phone = entry.phone.flatMap { phone in sizeOptions[resolved]?.contains { $0.size == phone.size } == true ? phone : nil }
            return Tile(id: entry.id, kind: resolved, link: link, size: size, icon: entry.icon, color: entry.color, label: entry.label, options: entry.options ?? [:], phone: phone, when: entry.when, at: entry.at ?? [:])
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

        func covers(_ cell: Cell, _ span: TileSize) -> Bool {
            guard cell.row + span.rows <= taken.count else { return false }
            for row in cell.row..<(cell.row + span.rows) {
                for column in cell.column..<(cell.column + span.columns) where column >= columns || !taken[row][column] { return false }
            }
            return true
        }

        mutating func take(_ cell: Cell, _ span: TileSize) {
            while taken.count < cell.row + span.rows { taken.append(Array(repeating: false, count: columns)) }
            for row in cell.row..<(cell.row + span.rows) {
                for column in cell.column..<(cell.column + span.columns) { taken[row][column] = true }
            }
        }

        /// The first row from `from` with a spot the span fits, the column nearest `from`'s first.
        func below(_ span: TileSize, from: Cell) -> Cell {
            let candidates = (0...max(0, columns - span.columns)).sorted { (abs($0 - from.column), $0) < (abs($1 - from.column), $1) }
            var row = from.row
            while true {
                if let column = candidates.first(where: { fits(Cell(column: $0, row: row), span) }) { return Cell(column: column, row: row) }
                row += 1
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

    /// `yielding` tiles, hidden on this screen, claim their saved cell only after the rest, so a tile shown here keeps a
    /// cell it shares with one kept for another kind of screen.
    static func arrange(_ tiles: [Tile], columns: Int, placed: Bool, yielding: Set<String> = [], span spanOf: (Tile) -> TileSize = \.size) -> [String: Cell] {
        var board = Board(columns: columns)
        var cells: [String: Cell] = [:]
        if placed {
            for tile in tiles.filter({ !yielding.contains($0.id) }) + tiles.filter({ yielding.contains($0.id) }) {
                let span = within(spanOf(tile), columns)
                if let cell = tile.at[String(columns)], board.fits(cell, span) {
                    board.take(cell, span)
                    cells[tile.id] = cell
                }
            }
        }
        for tile in tiles where cells[tile.id] == nil {
            let span = within(spanOf(tile), columns)
            let cell = board.first(span)
            board.take(cell, span)
            cells[tile.id] = cell
        }
        return cells
    }

    /// Ports `moveTo`: `id` dropped at `target`; tiles it covers move into the spot it left when they fit. Any other tile in
    /// the way, in reading order, moves down to the first row with room near its column, pushing the tiles after it, so
    /// every tile stays in the run of the grid rather than jumping to its end.
    static func move(_ cells: [String: Cell], id: String, to target: Cell, spans: [String: TileSize], columns: Int) -> [String: Cell] {
        let span = within(spans[id] ?? TileSize(1, 1), columns)
        let at = Cell(column: max(0, min(target.column, columns - span.columns)), row: max(0, target.row))
        func covers(_ other: String) -> Bool {
            guard let cell = cells[other] else { return false }
            let size = within(spans[other] ?? TileSize(1, 1), columns)
            return cell.column < at.column + span.columns && at.column < cell.column + size.columns && cell.row < at.row + span.rows && at.row < cell.row + size.rows
        }
        var board = Board(columns: columns)
        board.take(at, span)
        var next = [id: at]
        for (other, cell) in cells.sorted(by: { order($0.value, $1.value) }) where other != id {
            let size = within(spans[other] ?? TileSize(1, 1), columns)
            let home = covers(other) ? cells[id].flatMap { board.fits($0, size) ? $0 : nil } : nil
            let spot = board.fits(cell, size) ? cell : home ?? board.below(size, from: cell)
            board.take(spot, size)
            next[other] = spot
        }
        return next
    }

    /// Where tiles go when `id` is let go with the finger over `finger` and its own corner nearest `landing`. A tile of
    /// the same size under the finger trades places with it and nothing else moves; otherwise `id` moves to `landing`.
    /// A `packed` grid, a phone's, then lays the new reading order out first fit, the way it is drawn once saved.
    static func plan(_ cells: [String: Cell], id: String, over finger: Cell, landing: Cell, spans: [String: TileSize], columns: Int, packed: Bool) -> [String: Cell] {
        let span = { (tile: String) in within(spans[tile] ?? TileSize(1, 1), columns) }
        let under = cells.first { other, cell in
            other != id && (cell.column..<(cell.column + span(other).columns)).contains(finger.column) && (cell.row..<(cell.row + span(other).rows)).contains(finger.row)
        }
        var next: [String: Cell]
        if let under, let from = cells[id], span(under.key) == span(id) {
            next = cells
            next[id] = under.value
            next[under.key] = from
        } else {
            next = move(cells, id: id, to: landing, spans: spans, columns: columns)
        }
        guard packed, next != cells else { return next }
        var board = Board(columns: columns)
        return next.sorted { order($0.value, $1.value) }.reduce(into: [:]) { packed, entry in
            let cell = board.first(span(entry.key))
            board.take(cell, span(entry.key))
            packed[entry.key] = cell
        }
    }

    /// Ports `collapse`: the cells without the `hidden` tiles. In reading order, each tile left moves up its column, then
    /// left along its row, into cells a hidden or moved tile gave up, and a row left empty closes. A gap left on purpose stays.
    static func collapse(_ cells: [String: Cell], spans: [String: TileSize], columns: Int, hidden: Set<String>) -> [String: Cell] {
        guard cells.keys.contains(where: hidden.contains) else { return cells }
        let span = { (id: String) in within(spans[id] ?? TileSize(1, 1), columns) }
        var used = Board(columns: columns)
        for (id, cell) in cells { used.take(cell, span(id)) }
        var next = cells.filter { !hidden.contains($0.key) }
        func overlaps(_ a: Cell, _ one: TileSize, _ b: Cell, _ two: TileSize) -> Bool {
            a.column < b.column + two.columns && b.column < a.column + one.columns && a.row < b.row + two.rows && b.row < a.row + one.rows
        }
        for id in next.keys.sorted(by: { order(next[$0]!, next[$1]!) }) {
            let size = span(id)
            func free(_ cell: Cell) -> Bool {
                used.covers(cell, size) && next.allSatisfy { $0.key == id || !overlaps(cell, size, $0.value, span($0.key)) }
            }
            guard var at = next[id] else { continue }
            while at.row > 0, free(Cell(column: at.column, row: at.row - 1)) { at.row -= 1 }
            while at.column > 0, free(Cell(column: at.column - 1, row: at.row)) { at.column -= 1 }
            next[id] = at
        }
        func rows(_ map: [String: Cell]) -> Set<Int> { Set(map.flatMap { id, cell in cell.row..<(cell.row + span(id).rows) }) }
        let after = rows(next)
        for row in rows(cells).subtracting(after).sorted(by: >) {
            for (id, cell) in next where cell.row > row { next[id] = Cell(column: cell.column, row: cell.row - 1) }
        }
        return next
    }

    /// Reading order, top row first.
    static func order(_ a: Cell, _ b: Cell) -> Bool { a.row != b.row ? a.row < b.row : a.column < b.column }

    /// Packs tiles in list order without filling gaps behind the last one, so the cells read in the same order as the list.
    static func flow(_ tiles: [Tile], columns: Int) -> [String: Cell] {
        var board = Board(columns: columns)
        var cells: [String: Cell] = [:]
        var cursor = Cell(column: 0, row: 0)
        for tile in tiles {
            let span = within(tile.size, columns)
            var cell = cursor
            while !board.fits(cell, span) {
                cell = cell.column + 1 > columns - span.columns ? Cell(column: 0, row: cell.row + 1) : Cell(column: cell.column + 1, row: cell.row)
            }
            board.take(cell, span)
            cells[tile.id] = cell
            cursor = cell
        }
        return cells
    }
}

/// A phone's arrangement, worked out when drawn and never saved. Tiles keep the order they read on the four-column grid
/// and the template picked for them on a phone, or else one worked out from their shared size; lists, cramped sizes and
/// three-column tiles take the full width.
enum PhoneLayout {
    private static let wider: [String: [TileSize]] = [
        "2x3": [TileSize(4, 3)], "3x3": [TileSize(4, 3), TileSize(4, 2)],
    ]
    private static let instead: [String: [String: TileSize]] = [
        "sensor": ["2x2": TileSize(4, 2)], "activity": ["4x2": TileSize(2, 2)], "energy": ["4x2": TileSize(2, 2)],
    ]
    private static let lists: Set<String> = [
        "activity", "calendar", "reminders", "todo", "timers", "medications", "plants", "packages", "departures", "bins", "appliances", "notes",
        "people", "announce", "energy", "wifi", "health",
    ]
    private static let cramped: [String: Set<String>] = [
        "leak": ["2x1"], "clock": ["2x2"], "countdown": ["2x2"], "vacuum": ["2x2"], "media_player": ["2x2"],
    ]

    /// The cells a tile covers on a phone, which can be wider than the template it draws. A 4x3 thermostat is two rows,
    /// since a phone's rows are taller than a tablet's: the dial takes the tile's height with the name and modes beside it.
    static func span(_ tile: Tile) -> TileSize {
        if tile.kind == "media_player", tile.size == TileSize(4, 2), tile.options.text("variant") == "upnext" { return TileSize(4, 4) }
        if tile.kind == "thermostat", tile.size == TileSize(4, 3) { return TileSize(4, 2) }
        return lists.contains(tile.kind) || cramped[tile.kind]?.contains(tile.size.description) == true ? TileSize(4, tile.size.rows) : tile.size
    }

    static func size(_ tile: Tile) -> TileSize {
        if let phone = tile.phone { return phone.size }
        if tile.kind == "camera" { return TileSize(4, 2) }
        if tile.kind == "thermostat" { return TileSize(4, tile.size.rows >= 3 ? 3 : 2) }
        if let replaced = instead[tile.kind]?[tile.size.description] { return replaced }
        let allowed = DashboardLayout.sizeOptions[tile.kind]?.map(\.size) ?? []
        return wider[tile.size.description]?.first { allowed.contains($0) } ?? tile.size
    }

    /// The tile as a phone draws it: at its phone template, with that template's variant.
    static func drawn(_ tile: Tile) -> Tile {
        var drawn = tile
        drawn.size = size(tile)
        if let phone = tile.phone { drawn.options["variant"] = phone.variant.map(JSONValue.string) }
        drawn.at = [:]
        return drawn
    }

    /// The template a phone draws for a tile with no phone template of its own.
    static func template(_ tile: Tile) -> PhoneTemplate {
        tile.phone ?? PhoneTemplate(size: size(tile), variant: tile.options.text("variant"))
    }

    /// The template a phone draws now, as one the tile can keep, so a change to its shared size leaves the phone alone.
    static func frozen(_ tile: Tile) -> PhoneTemplate? {
        let template = template(tile)
        return DashboardLayout.sizeOptions[tile.kind]?.contains { $0.size == template.size } == true ? template : nil
    }

    static func tiles(_ tiles: [Tile]) -> [Tile] {
        let cells = Placement.arrange(tiles, columns: 4, placed: true)
        return tiles
            .sorted { Placement.order(cells[$0.id] ?? Cell(column: 0, row: 0), cells[$1.id] ?? Cell(column: 0, row: 0)) }
            .map(drawn)
    }
}
