import SwiftUI

/// The household's own lists, kept as widget items: bins, doses, countdowns, notes, Wi-Fi, timers, plants, packages, and appliances.
struct HouseholdTile: View {
    static let kinds: Set<String> = ["bins", "medications", "countdown", "notes", "wifi", "timers", "plants", "packages", "appliances"]
    let tile: Tile
    @Environment(HomeStore.self) private var store

    var body: some View {
        let widgets = store.snapshot?.widgets ?? []
        switch tile.kind {
        case "bins": BinsTile(tile: tile, bins: widgets.decoded("bin", as: Bin.self))
        case "medications": MedicationsTile(tile: tile, items: widgets.decoded("medication", as: Medication.self))
        case "countdown": CountdownTile(tile: tile, item: Self.linked(tile, widgets.decoded("countdown", as: Countdown.self)))
        case "notes": NotesTile(tile: tile, notes: widgets.decoded("note", as: Note.self))
        case "wifi": WifiTile(tile: tile, item: Self.linked(tile, widgets.decoded("wifi", as: GuestWifi.self)))
        case "timers": TimersTile(tile: tile, timers: widgets.decoded("timer", as: HouseTimer.self))
        case "plants": PlantsTile(tile: tile, plants: widgets.decoded("plant", as: Plant.self))
        case "packages": PackagesTile(tile: tile, parcels: widgets.decoded("package", as: Parcel.self))
        default: AppliancesTile(tile: tile, appliances: widgets.decoded("appliance", as: Appliance.self))
        }
    }

    /// Countdown and Wi-Fi tiles show the one item linked to them, or the first saved while none is.
    static func linked<T>(_ tile: Tile, _ items: [(item: WidgetItem, data: T)]) -> (item: WidgetItem, data: T)? {
        items.first { $0.item.id == tile.options.itemId } ?? (tile.options.itemId == nil ? items.first : nil)
    }
}

/// Every household tile opens its sheet on a tap or a hold, like the web's manage button.
struct HouseholdSurface: ViewModifier {
    let tile: Tile
    @Environment(\.openTile) private var open

    func body(content: Content) -> some View {
        content.tileSurface(.rest).tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
    }
}

extension View {
    func householdSurface(_ tile: Tile) -> some View { modifier(HouseholdSurface(tile: tile)) }
}

/// A widget's title and one line about it, above its list.
struct HouseholdPanel<Content: View>: View {
    let tile: Tile
    let title: String
    var meta: String?
    var warn = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Text(tile.label ?? title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if let meta { Text(meta).font(.caption).foregroundStyle(warn ? Color.activityWarning : .secondary).lineLimit(1).minimumScaleFactor(0.8) }
            }
            content
            Spacer(minLength: 0)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .householdSurface(tile)
    }
}

/// The friendly first state of a widget with nothing in it yet.
struct SetupTile: View {
    let tile: Tile
    let symbol: String
    let title: String
    let hint: String
    let tone: String

    var body: some View {
        let wide = tile.size.rows == 1
        let layout = wide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 6))
        layout {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(Color(hex: tone))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(hex: tone).opacity(0.16)))
            VStack(alignment: wide ? .leading : .center, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                Text(hint).font(.caption).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(wide ? .leading : .center)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .householdSurface(tile)
    }
}

/// The sheet a household tile opens: what it shows, live, above the web's editor for its items.
struct HouseholdSheet: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store

    var body: some View {
        let widgets = store.snapshot?.widgets ?? []
        VStack(alignment: .leading, spacing: 18) {
            Text(Self.descriptions[tile.kind] ?? "").font(.subheadline).foregroundStyle(.secondary)
            switch tile.kind {
            case "bins": BinsEditor(bins: widgets.decoded("bin", as: Bin.self))
            case "medications": MedicationsSheet(items: widgets.decoded("medication", as: Medication.self))
            case "countdown": CountdownSheet(tile: tile, item: HouseholdTile.linked(tile, widgets.decoded("countdown", as: Countdown.self)))
            case "notes": NotesSheet(notes: widgets.decoded("note", as: Note.self))
            case "wifi": WifiSheet(tile: tile, item: HouseholdTile.linked(tile, widgets.decoded("wifi", as: GuestWifi.self)))
            case "timers": TimersSheet(tile: tile, timers: widgets.decoded("timer", as: HouseTimer.self))
            case "plants": PlantsEditor(plants: widgets.decoded("plant", as: Plant.self))
            case "packages": PackagesEditor(parcels: widgets.decoded("package", as: Parcel.self))
            default: AppliancesEditor(appliances: widgets.decoded("appliance", as: Appliance.self))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private static let descriptions = [
        "bins": "Each bin, the day it is collected, and how often.",
        "medications": "Who takes what, and when. Doses reset each day.",
        "countdown": "A date to count down to.",
        "notes": "Sticky notes for everyone at home.",
        "wifi": "The password is encrypted, and only shown on your dashboard.",
        "timers": "Every open screen counts down together.",
        "plants": "How often each one needs water.",
        "packages": "What is on the way. Add a tracking number and Hearth links to it.",
        "appliances": "Pick the power plug or monitor each one runs on. Hearth spots a cycle from the power it draws.",
    ]
}
