import SwiftUI

/// Wall tablet mode for this device, as the web's Wall tablet section: the switch, the resting screen, and a row for each
/// thing most people set once (the clock, photos, night, waking, and moments), each unfolding its settings beneath it.
struct WallSettingsView: View {
    enum Part: String {
        case clock, photos, night, waking, moments
    }

    @Environment(WallController.self) private var wall
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var open: Part?
    @State private var guidedAccess = UIAccessibility.isGuidedAccessEnabled

    var body: some View {
        @Bindable var wall = wall
        main($wall.settings)
            .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.guidedAccessStatusDidChangeNotification)) { _ in
                guidedAccess = UIAccessibility.isGuidedAccessEnabled
            }
    }

    // MARK: The section

    private func main(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        return SettingsPage(title: "Wall tablet", description: "A calm screen that stays on the wall.") {
            SettingsPanel {
                PanelRow(icon: "ipad", title: "Use this screen as a wall tablet",
                         meta: "Always on, dimmed at night, and resting on a clock. Each tablet keeps its own settings.") {
                    Toggle("Use this screen as a wall tablet", isOn: settings.enabled.animation(WallMotion.wake)).labelsHidden()
                }
                if !value.enabled {
                    StackedRow(title: "Resting on a clock", meta: "When no one is using it, the screen rests on a clock like this, then dims at night.") {
                        FacePreview(settings: value, night: false)
                        if !store.isDemo, let url = URL(string: app.server) {
                            Link("How it works", destination: URL(string: "guide#wall", relativeTo: url) ?? url)
                                .font(.subheadline.weight(.medium)).underline().tint(.primary)
                        }
                    }
                }
            }
            if value.enabled {
                SettingsPanel { resting(settings) }
                if value.restOn != .dark {
                    SettingsPanel {
                        row(.clock, "Clock", value.clockFace.rawValue.capitalized)
                        if open == .clock { clock(settings) }
                    }
                }
                SettingsPanel {
                    if value.restOn == .photos {
                        row(.photos, "Photos", "Every \(Int(value.frameSeconds)) s")
                        if open == .photos { photos(settings) }
                    }
                    row(.night, "At night", value.dimAtNight ? "\(Self.time(value.dimFrom)) to \(Self.time(value.dimTo))" : "Off")
                    if open == .night { night(settings) }
                    row(.waking, "Waking", value.keepAwake == .always ? "Always on" : value.keepAwake == .inUse ? "While in use" : "Auto-Lock")
                    if open == .waking { waking(settings) }
                    row(.moments, "Full-screen moments", value.moments == .all ? "Every device" : value.moments == .chosen ? "Chosen devices" : "Off")
                    if open == .moments { moments(settings) }
                }
                if store.isDemo { tryIt }
            }
        }
    }

    /// One part's row, which unfolds it and folds whichever was open.
    private func row(_ part: Part, _ title: String, _ value: String) -> some View {
        PageRow(title: title, value: value, open: open == part) {
            withAnimation(.smooth(duration: 0.3)) { open = open == part ? nil : part }
        }
    }

    @ViewBuilder private func resting(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        StackedRow(title: "Resting screen", meta: value.idleMinutes == 0 ? "It rests only when you choose Rest the screen."
                   : value.restOn == .dark ? "A near-black screen. Moments still show over it."
                   : value.restOn == .photos ? (value.frameAtNight ? "Your photos drift by, with the time over them." : "Your photos by day, with the time over them, and the clock at night.")
                   : "What this screen shows when no one is using it. The backlight dims while it rests.") {
            FacePreview(settings: value.showing(value.clockFace, rest: value.restOn), night: false)
            SegmentedChoice(options: WallSettings.RestOn.allCases.map { ($0, $0.title) }, selection: settings.restOn)
            SettingsSlider(title: "Rest after", value: value.idleMinutes == 0 ? "Never" : "\(Int(value.idleMinutes)) min", amount: settings.idleMinutes, range: 0...30)
            Button("Rest the screen now") { wall.rest() }.buttonStyle(.settings())
        }
    }

    // MARK: Parts

    @ViewBuilder private func clock(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let hands = value.clockFace == .analog || value.clockFace == .luxury
        StackedRow(title: "Face", meta: value.restOn == .photos && value.dimAtNight ? "Shown at night, instead of photos." : nil) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: sizeClass == .regular ? 3 : 2), spacing: 16) {
                ForEach(WallSettings.Face.allCases, id: \.self) { face in
                    let chosen = value.clockFace == face
                    Button { Haptics.tick(); settings.wrappedValue.clockFace = face } label: {
                        VStack(spacing: 8) {
                            FacePreview(settings: value.showing(face), night: false, chosen: chosen)
                            Text(face.rawValue.capitalized).font(.subheadline.weight(.medium)).foregroundStyle(chosen ? .primary : .secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
        StackedRow(title: "Look") {
            Swatches(title: value.clockFace == .luxury ? "Dial" : "Colour",
                     palette: value.clockFace == .luxury ? WallPalette.dial : value.clockFace == .analog ? WallPalette.face : WallPalette.clock, settings: settings)
            if value.clockFace == .digital {
                SegmentedChoice(options: [(WallSettings.DigitLayout.inline, "Side by side"), (.stacked, "Stacked")], selection: settings.digitLayout)
                SettingsSlider(title: "Size", value: "\(Int((value.digitScale * 100).rounded()))%", amount: settings.digitScale, range: 0.7...1.3, step: 0.05)
            }
            if hands {
                HandSwatches(analog: value.clockFace == .analog, hand: settings.handColor)
                SegmentedChoice(options: [(WallSettings.SecondHand.tick, "Ticks"), (.smooth, "Sweeps"), (.off, "None")], selection: settings.secondHand)
            }
            SettingsSlider(title: "Brightness by day", value: "\(Int((value.clockBrightness * 100).rounded()))%", amount: settings.clockBrightness, range: 0.15...1, step: 0.05)
        }
    }

    private func photos(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        return StackedRow(title: "Your photos", meta: "Add photos or connect an Immich album in Hearth on the web.") {
            SegmentedChoice(options: [(WallSettings.PhotoSource.uploads, "Your photos"), (.immich, "Immich album")], selection: settings.frameSource)
            SettingsSlider(title: "Each photo", value: "\(Int(value.frameSeconds)) s", amount: settings.frameSeconds, range: 10...120, step: 5)
            Text("Clock over photos").font(.subheadline.weight(.medium))
            SegmentedChoice(options: [(WallSettings.FrameClock.corner, "Lower left"), (.center, "Centre")], selection: settings.frameClock)
            if value.dimAtNight { SettingsToggle(title: "Photos at night too", isOn: settings.frameAtNight) }
        }
    }

    private func night(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let meta = !value.dimAtNight ? "The dashboard and the clock stay as they are by day, all night."
            : value.nightRed ? "The dashboard dims and the clock turns a dim red, to light the room as little as possible." : "The dashboard and the clock dim."
        return StackedRow(title: "Night", meta: meta) {
            SettingsToggle(title: "Dim at night", isOn: settings.dimAtNight.animation(.calm))
            if value.dimAtNight {
                HStack(spacing: 40) {
                    time("From", settings.dimFrom)
                    time("Until", settings.dimTo)
                }
                FacePreview(settings: value.showing(value.clockFace), night: true)
                SettingsToggle(title: "Red at night", isOn: settings.nightRed.animation(WallMotion.night))
                if value.nightRed {
                    SettingsSlider(title: "Red brightness", value: "\(Int((value.redBrightness * 100).rounded()))%", amount: settings.redBrightness, range: 0.05...0.6, step: 0.05)
                }
                SettingsSlider(title: "Dim the dashboard", value: "\(Int((value.dimLevel * 100).rounded()))%", amount: settings.dimLevel, range: 0...0.85, step: 0.05)
            }
        }
    }

    private func time(_ title: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium))
            DatePicker(title, selection: date(text), displayedComponents: .hourAndMinute).labelsHidden()
        }
    }

    @ViewBuilder private func waking(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let devices = store.snapshot?.devices ?? []
        let wakers = devices.filter { WakeGroup($0) != nil }
        StackedRow(title: "Keep the screen awake",
                   meta: value.keepAwake == .always ? "The screen stays on while Hearth is open. A touch, or a change on a device under Wake on, wakes it from rest."
                   : value.keepAwake == .inUse ? "Stays on while in use and after a device under Wake on wakes it, then the tablet's Auto-Lock takes over."
                   : "The tablet's own Auto-Lock decides.") {
            SegmentedChoice(options: [(WallSettings.KeepAwake.always, "Always"), (.inUse, "While in use"), (.never, "Never")], selection: settings.keepAwake)
            if value.keepAwake == .inUse {
                SettingsSlider(title: "Stay awake for", value: "\(Int(value.awakeMinutes)) min", amount: settings.awakeMinutes, range: 1...30)
            }
        }
        if !wakers.isEmpty {
            StackedRow(title: "Wake on", meta: "A ticked device opening or closing, locking or unlocking, seeing someone, or ringing wakes the screen and plays its moment. A water leak always does. "
                       + "Hearth can only wake a screen it is keeping on: Keep the screen awake set to Always, or While in use within its time. If iPadOS has auto-locked the screen, nothing can turn it back on."
                       + (guidedAccess ? " Guided Access has its own Display Auto-Lock: set it to Never in Settings → Accessibility → Guided Access so these can wake the screen." : "")) {
                if value.keepAwake == .never {
                    Label("Keep the screen awake is Never, so these won't wake the screen.", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.orange)
                }
                Checklist(sections: WakeGroup.allCases.compactMap { group in
                    let list = wakers.filter { WakeGroup($0) == group }
                    return list.isEmpty ? nil : (group.title, list.map { ($0, $0.room ?? "No room") })
                }, chosen: Binding {
                    Array(value.waking(devices))
                } set: { settings.wrappedValue.wakeOn = $0 })
            }
        }
        PanelRow(title: "Wake on approach", meta: "While the screen rests, the front camera looks twice a second for someone in front of it. Nothing is recorded or sent, and the camera light stays on while it watches."
                 + (value.wakeOnApproach ? " While it is on, the iPad never auto-locks: iOS keeps the screen on while the camera runs." : "")) {
            Toggle("Wake on approach", isOn: settings.wakeOnApproach).labelsHidden()
        }
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let holders = DisplayHolds.holders
            StackedRow(title: "Auto-Lock", meta: "What Hearth is running right now that keeps this iPad from turning its screen off."
                       + (guidedAccess ? " Guided Access is on, so its own Display Auto-Lock sets when the screen turns off." : "")) {
                Text(holders.isEmpty ? "Allowed" : "Blocked by: \(holders.joined(separator: ", "))")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(holders.isEmpty ? .green : .orange)
                    .accessibilityIdentifier("autoLockStatus")
            }
        }
    }

    private func moments(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let kinds = ["light": "Light", "fan": "Fan", "lock": "Lock", "cover": "Door", "binary_sensor": "Door or window"]
        let devices = (store.snapshot?.devices ?? []).filter { device in
            switch device {
            case .light, .fan, .lock: true
            case .cover(let cover): ["garage", "gate", "door"].contains(cover.coverClass)
            case .binarySensor(let sensor): ["door", "window", "garage", "opening"].contains(sensor.sensorClass)
            default: false
            }
        }
        return StackedRow(title: "Moments",
                          meta: (value.moments == .all ? "A light, lock, door, or garage changed elsewhere plays a short scene across the screen." : value.moments == .chosen ? "Only the devices ticked below play a scene across the screen." : "Changes stay on their tiles.") + " A water leak always shows.") {
            SegmentedChoice(options: [(WallSettings.Moments.all, "Every device"), (.chosen, "Chosen devices"), (.off, "Off")], selection: settings.moments)
            if value.moments != .off { SettingsToggle(title: "Also while the screen rests", isOn: settings.momentsResting) }
            if value.moments == .chosen {
                Checklist(sections: Checklist.byRoom(devices.map { ($0, kinds[$0.kind] ?? "") }), chosen: settings.momentDevices)
            }
        }
    }

    // MARK: Demo

    private var tryIt: some View {
        SettingsPanel {
            StackedRow(title: "Try it", meta: "The screen rests, then four seconds later wakes or plays its moment as it would at home.") {
                FlowLayout(spacing: 8) {
                    Button("Motion in the hallway") { wall.simulate(.motion) }
                    Button("A doorbell ring") { wall.simulate(.doorbell) }
                    Button("The garage door, from another phone") { wall.simulate(.garage) }
                    Button("A light, from another phone") { wall.simulate(.light) }
                }
                .buttonStyle(.settings(small: true))
            }
        }
    }

    private static func time(_ text: String) -> String {
        Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(WallSettings.minutes(text)) * 60).formatted(date: .omitted, time: .shortened)
    }

    private func date(_ text: Binding<String>) -> Binding<Date> {
        Binding {
            Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(WallSettings.minutes(text.wrappedValue)) * 60)
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            text.wrappedValue = WallSettings.time((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        }
    }
}

/// A row that unfolds one part's settings beneath it, with what it is set to beside its name.
private struct PageRow: View {
    let title: String
    let value: String
    let open: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tick()
            action()
        } label: {
            HStack(spacing: 12) {
                Text(title).font(.callout.weight(.medium)).foregroundStyle(.primary)
                Spacer(minLength: 8)
                Text(value).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(SettingsInk.muted)
                    .rotationEffect(.degrees(open ? 90 : 0))
            }
            .rowInsets()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityHint(open ? "Hides its settings" : "Shows its settings")
    }
}

private extension WallSettings {
    func showing(_ face: Face, rest: RestOn = .clock) -> WallSettings {
        var copy = self
        copy.clockFace = face
        copy.frame = false
        copy.darkRest = rest == .dark
        return copy
    }
}

private extension Array where Element == String {
    mutating func toggle(_ id: String) {
        if let index = firstIndex(of: id) { remove(at: index) } else { append(id) }
    }
}

/// Devices to tick in titled groups, as the web's device checklist, each with a detail under its name.
private struct Checklist: View {
    let sections: [(String, [(Device, String)])]
    @Binding var chosen: [String]

    /// Grouped by room, with what each device is under its name.
    static func byRoom(_ items: [(Device, String)]) -> [(String, [(Device, String)])] {
        Dictionary(grouping: items) { $0.0.room ?? "No room" }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(sections, id: \.0) { title, list in
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    ForEach(list, id: \.0.id) { device, detail in
                        Toggle(isOn: Binding(get: { chosen.contains(device.id) }, set: { _ in chosen.toggle(device.id) })) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(device.name)
                                Text(detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(CheckToggle())
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SettingsInk.well))
            }
        }
    }
}

/// The clock colours as swatches in the chosen face's own tones, then the person's own colour.
private struct Swatches: View {
    let title: String
    let palette: [String: OKLCH]
    @Binding var settings: WallSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                ForEach(WallPalette.names, id: \.self) { name in
                    Swatch(color: palette[name]!.color, chosen: settings.clockColor == name) { settings.clockColor = name }
                        .accessibilityLabel(name.capitalized)
                }
                ColorPicker("Your own colour", selection: Binding { Color(hex: settings.customColor) } set: { settings.customColor = WallPalette.hex($0); settings.clockColor = "custom" }, supportsOpacity: false)
                    .labelsHidden()
                    .overlay(Circle().stroke(Color.primary, lineWidth: settings.clockColor == "custom" ? 2 : 0).padding(-4))
            }
        }
    }
}

/// The analog face's hands take its colour, so there this picks only its accent, which black would hide on the dark dial.
private struct HandSwatches: View {
    let analog: Bool
    @Binding var hand: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(analog ? "Accent" : "Hands").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                ForEach(WallPalette.handChoices.filter { !analog || $0.label != "Black" }, id: \.label) { choice in
                    Swatch(color: choice.hex.map(Color.init(hex:)) ?? (analog ? AnalogFace.ember.color : nil), chosen: hand == choice.hex) { hand = choice.hex }
                        .accessibilityLabel(analog && choice.hex == nil ? "Ember" : choice.label)
                }
                ColorPicker("Your own hand colour", selection: Binding { Color(hex: hand ?? "#ffffff") } set: { hand = WallPalette.hex($0) }, supportsOpacity: false)
                    .labelsHidden()
            }
        }
    }
}

private struct Swatch: View {
    let color: Color?
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color ?? .clear)
                .overlay { if color == nil { Image(systemName: "circle.slash").foregroundStyle(.secondary) } }
                .overlay(Circle().stroke(.primary.opacity(0.15), lineWidth: 1))
                .frame(width: 28, height: 28)
                .padding(3)
                .overlay(Circle().stroke(chosen ? Color.primary : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The resting screen at this device's own proportions on its side, scaled into Settings, with its screen's rounded corners.
/// `chosen` rings it as a choice.
struct FacePreview: View {
    let settings: WallSettings
    let night: Bool
    var chosen: Bool?
    @Environment(HomeStore.self) private var store

    var body: some View {
        let screen = Self.screen
        GeometryReader { proxy in
            let scale = proxy.size.width / screen.width
            let corner = max(8, Self.corner * scale)
            ZStack {
                RadialGradient(colors: [OKLCH(0.22, 0.01, 260).color, OKLCH(0.08, 0.005, 260).color], center: .top, startRadius: 0, endRadius: 1400)
                Color.black.opacity(night ? 1 : 0)
                if !settings.darkRest {
                    RestFace(settings: settings, night: night, sun: store.snapshot?.sun, size: screen)
                        .compositingGroup()
                        .opacity(settings.restBrightness(night: night))
                }
            }
            .frame(width: screen.width, height: screen.height)
            .environment(\.colorScheme, .dark)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay {
                if let chosen {
                    RoundedRectangle(cornerRadius: corner + 3, style: .continuous)
                        .strokeBorder(chosen ? Color.primary : .clear, lineWidth: 1.75)
                        .padding(-3)
                }
            }
        }
        .aspectRatio(screen.width / screen.height, contentMode: .fit)
        .padding(chosen == nil ? 0 : 3)
        .frame(maxWidth: 520 + (chosen == nil ? 0 : 6))
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// This device's screen, longer side across, as a tablet on its side or a phone on its side would rest.
    private static var screen: CGSize {
        let bounds = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.size ?? CGSize(width: 1366, height: 1024)
        return CGSize(width: max(bounds.width, bounds.height), height: min(bounds.width, bounds.height))
    }

    /// The screen's own corner radius in points, roughly: a phone's corners are far rounder than a tablet's.
    private static var corner: CGFloat { UIDevice.current.userInterfaceIdiom == .phone ? 55 : 18 }
}
