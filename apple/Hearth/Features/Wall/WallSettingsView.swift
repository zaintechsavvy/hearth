import SwiftUI

/// Wall tablet mode for this device, laid out like the web's Wall tablet section: the switch, then the resting screen, waking, and night.
struct WallSettingsView: View {
    @Environment(WallController.self) private var wall
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app

    private static let wakeClasses = ["motion": "Motion sensor", "occupancy": "Presence sensor", "door": "Door sensor", "opening": "Opening sensor", "garage": "Garage door sensor"]

    var body: some View {
        @Bindable var wall = wall
        let settings = wall.settings
        SettingsPage(title: "Wall tablet", description: "A calm screen that stays on the wall.") {
            SettingsPanel {
                PanelRow(icon: "ipad", title: "Use this screen as a wall tablet",
                         meta: "Always on, dimmed at night, and resting on a clock. These settings stay on this device, so each tablet can behave differently.") {
                    Toggle("Use this screen as a wall tablet", isOn: $wall.settings.enabled.animation(.smooth)).labelsHidden()
                }
                if !settings.enabled {
                    StackedRow(title: "Resting on a clock", meta: "When no one is using it, the screen rests on a clock like this, then dims at night.") {
                        FacePreview(settings: settings, night: false)
                        if !store.isDemo, let url = URL(string: app.server) {
                            Link("How it works", destination: URL(string: "guide#wall", relativeTo: url) ?? url)
                                .font(.subheadline.weight(.medium)).underline().tint(.primary)
                        }
                    }
                }
            }
            if settings.enabled {
                SettingsPanel { resting($wall.settings) }
                SettingsPanel { waking($wall.settings) }
                SettingsPanel {
                    night($wall.settings)
                    MoreOptions { moments($wall.settings) }
                }
                if store.isDemo { tryIt }
            }
        }
    }

    // MARK: Resting screen

    @ViewBuilder private func resting(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        StackedRow(title: "Resting screen", meta: value.idleMinutes == 0 ? "It rests only when you choose Rest the screen now."
                   : value.restOn == .dark ? "A near-black screen. Moments still show over it."
                   : value.restOn == .photos ? (value.frameAtNight ? "Your photos drift by, with the time over them." : "Your photos by day, with the time over them, and a clock at night.")
                   : "What this screen shows when no one is using it. The backlight dims while it rests.") {
            SettingsSlider(title: "Rest after", value: value.idleMinutes == 0 ? "Never" : "\(Int(value.idleMinutes)) min", amount: settings.idleMinutes, range: 0...30)
            SegmentedChoice(options: WallSettings.RestOn.allCases.map { ($0, $0.title) }, selection: settings.restOn)
            if value.restOn == .clock { clockOptions(settings) }
            Button("Rest the screen now") { wall.rest() }.buttonStyle(.settings())
        }
        if value.restOn == .photos {
            StackedRow(title: "Photos", meta: "Add photos or connect an Immich album in Hearth on the web.") {
                SegmentedChoice(options: [(WallSettings.PhotoSource.uploads, "Your photos"), (.immich, "Immich album")], selection: settings.frameSource)
                SettingsSlider(title: "Each photo", value: "\(Int(value.frameSeconds)) s", amount: settings.frameSeconds, range: 10...120, step: 5)
                Text("Clock over photos").font(.subheadline).foregroundStyle(.secondary)
                SegmentedChoice(options: [(WallSettings.FrameClock.corner, "Lower left"), (.center, "Centre")], selection: settings.frameClock)
                SettingsToggle(title: "Photos at night too", isOn: settings.frameAtNight)
            }
            if !value.frameAtNight {
                StackedRow(title: "Clock at night", meta: "Shown instead of photos at night.") { clockOptions(settings) }
            }
        }
    }

    @ViewBuilder private func clockOptions(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let hands = value.clockFace == .analog || value.clockFace == .luxury
        FacePreview(settings: value.showing(value.clockFace), night: false)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 12)], spacing: 12) {
            ForEach(WallSettings.Face.allCases, id: \.self) { face in
                let chosen = value.clockFace == face
                Button { Haptics.tick(); settings.wrappedValue.clockFace = face } label: {
                    VStack(spacing: 8) {
                        FacePreview(settings: value.showing(face), night: false, width: 132)
                            .padding(3)
                            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(chosen ? Color.primary : .clear, lineWidth: 1.75))
                        Text(face.rawValue.capitalized).font(.subheadline.weight(.medium)).foregroundStyle(chosen ? .primary : .secondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        Swatches(title: value.clockFace == .luxury ? "Dial" : value.clockFace == .analog ? "Face" : "Colour",
                 palette: value.clockFace == .luxury ? WallPalette.dial : value.clockFace == .analog ? WallPalette.face : WallPalette.clock, settings: settings)
        MoreOptions(label: "More clock options", inline: true) {
            if value.clockFace == .digital {
                SegmentedChoice(options: [(WallSettings.DigitLayout.inline, "Side by side"), (.stacked, "Stacked")], selection: settings.digitLayout)
                SettingsSlider(title: "Size", value: "\(Int((value.digitScale * 100).rounded()))%", amount: settings.digitScale, range: 0.7...1.3, step: 0.05)
            }
            if hands {
                HandSwatches(hand: settings.handColor)
                SegmentedChoice(options: [(WallSettings.SecondHand.tick, "Ticks"), (.smooth, "Sweeps"), (.off, "None")], selection: settings.secondHand)
            }
            SettingsSlider(title: "Brightness by day", value: "\(Int((value.clockBrightness * 100).rounded()))%", amount: settings.clockBrightness, range: 0.15...1, step: 0.05)
        }
    }

    // MARK: Waking

    @ViewBuilder private func waking(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let sensors = (store.snapshot?.devices ?? []).compactMap { device -> (Device, String)? in
            guard case .binarySensor(let sensor) = device, let words = Self.wakeClasses[sensor.sensorClass] else { return nil }
            return (device, words)
        }
        StackedRow(title: "Keep the screen awake",
                   meta: value.keepAwake == .always ? "The screen stays on while Hearth is open. A touch, a door, lock, or garage changing, or a ring wakes it from rest."
                   : value.keepAwake == .inUse ? "Stays on while in use and after the doorbell or a door, lock, or garage change, then the tablet's Auto-Lock takes over."
                   : "The tablet's own Auto-Lock decides.") {
            SegmentedChoice(options: [(WallSettings.KeepAwake.always, "Always"), (.inUse, "While in use"), (.never, "Never")], selection: settings.keepAwake)
            if value.keepAwake == .inUse {
                SettingsSlider(title: "Stay awake for", value: "\(Int(value.awakeMinutes)) min", amount: settings.awakeMinutes, range: 1...30)
            }
        }
        if !sensors.isEmpty {
            StackedRow(title: "Wake when someone walks by", meta: "Tick the sensors near this screen.") {
                Checklist(items: sensors.map { ($0.0, $0.1) }, chosen: settings.wakeSensors)
            }
        }
        PanelRow(title: "A doorbell ring wakes the screen", meta: "And shows the camera.") {
            Toggle("A doorbell ring wakes the screen", isOn: settings.doorbellCall).labelsHidden()
        }
        PanelRow(title: "Wake on approach", meta: "While the screen rests, the front camera looks twice a second for someone in front of it. Nothing is recorded or sent, and the camera light stays on while it watches.") {
            Toggle("Wake on approach", isOn: settings.wakeOnApproach).labelsHidden()
        }
    }

    // MARK: At night

    @ViewBuilder private func night(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        StackedRow(title: "At night", meta: value.nightRed ? "The dashboard dims and the clock turns a dim red, to light the room as little as possible." : "The dashboard and the clock dim.") {
            HStack(spacing: 40) {
                time("From", settings.dimFrom)
                time("Until", settings.dimTo)
            }
            FacePreview(settings: value.showing(value.clockFace), night: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            SettingsToggle(title: "Red at night", isOn: settings.nightRed)
            MoreOptions(label: "Brightness at night", inline: true) {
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

    // MARK: Moments

    @ViewBuilder private func moments(_ settings: Binding<WallSettings>) -> some View {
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
        StackedRow(title: "Full-screen moments",
                   meta: (value.moments == .all ? "A light, lock, door, or garage changed elsewhere plays a short scene across the screen." : value.moments == .chosen ? "Only the devices ticked below play a scene across the screen." : "Changes stay on their tiles.") + " A water leak always shows.") {
            SegmentedChoice(options: [(WallSettings.Moments.all, "Every device"), (.chosen, "Chosen devices"), (.off, "Off")], selection: settings.moments)
            if value.moments != .off { SettingsToggle(title: "Also while the screen rests", isOn: settings.momentsResting) }
            if value.moments == .chosen {
                Checklist(items: devices.map { ($0, kinds[$0.kind] ?? "") }, chosen: settings.momentDevices)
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

    private func date(_ text: Binding<String>) -> Binding<Date> {
        Binding {
            Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(WallSettings.minutes(text.wrappedValue)) * 60)
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            text.wrappedValue = WallSettings.time((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        }
    }
}

private extension WallSettings {
    func showing(_ face: Face) -> WallSettings {
        var copy = self
        copy.clockFace = face
        copy.frame = false
        copy.darkRest = false
        return copy
    }
}

private extension Array where Element == String {
    mutating func toggle(_ id: String) {
        if let index = firstIndex(of: id) { remove(at: index) } else { append(id) }
    }
}

/// Devices to tick, grouped by room as the web's device checklist, each with what it is under its name.
private struct Checklist: View {
    let items: [(Device, String)]
    @Binding var chosen: [String]

    var body: some View {
        let rooms = Dictionary(grouping: items) { $0.0.room ?? "No room" }.sorted { $0.key < $1.key }
        VStack(alignment: .leading, spacing: 12) {
            ForEach(rooms, id: \.key) { room, list in
                VStack(alignment: .leading, spacing: 8) {
                    Text(room).font(.caption.weight(.medium)).foregroundStyle(.secondary)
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

private struct HandSwatches: View {
    @Binding var hand: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hands").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                ForEach(WallPalette.handChoices, id: \.label) { choice in
                    Swatch(color: choice.hex.map(Color.init(hex:)), chosen: hand == choice.hex) { hand = choice.hex }
                        .accessibilityLabel(choice.label)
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

/// The resting screen as it shows on a tablet on its side, scaled into Settings.
struct FacePreview: View {
    let settings: WallSettings
    let night: Bool
    var width: CGFloat?
    @Environment(HomeStore.self) private var store
    private static let screen = CGSize(width: 1366, height: 1024)

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / Self.screen.width
            ZStack {
                RadialGradient(colors: [OKLCH(0.22, 0.01, 260).color, OKLCH(0.08, 0.005, 260).color], center: .top, startRadius: 0, endRadius: 1400)
                Color.black.opacity(night ? 1 : 0)
                if !settings.darkRest {
                    RestFace(settings: settings, night: night, sun: store.snapshot?.sun, size: Self.screen)
                        .opacity(settings.restBrightness(night: night))
                }
            }
            .frame(width: Self.screen.width, height: Self.screen.height)
            .environment(\.colorScheme, .dark)
            .scaleEffect(scale, anchor: .topLeading)
        }
        .aspectRatio(Self.screen.width / Self.screen.height, contentMode: .fit)
        .frame(width: width, height: width.map { $0 * Self.screen.height / Self.screen.width })
        .frame(maxWidth: width ?? 520)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: width == nil ? 16 : 10))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
