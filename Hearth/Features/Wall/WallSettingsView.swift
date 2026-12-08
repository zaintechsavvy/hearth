import SwiftUI

/// The Settings row that opens this screen's wall tablet settings. `-wallSettings YES` opens them at launch.
struct WallSettingsLink: View {
    @Environment(WallController.self) private var wall
    @State private var open = UserDefaults.standard.bool(forKey: "wallSettings")

    var body: some View {
        Section {
            Button { open = true } label: {
                LabeledContent {
                    HStack(spacing: 6) {
                        Text(wall.settings.enabled ? "On" : "Off")
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                } label: {
                    Label("Wall tablet", systemImage: "rectangle.inset.filled")
                }
            }
            .foregroundStyle(.primary)
        } header: {
            Text("This screen")
        } footer: {
            Text("A calm screen that stays on the wall.")
        }
        .navigationDestination(isPresented: $open) { WallSettingsView() }
    }
}

/// Wall tablet mode for this device, laid out like the web's Wall tablet section: the resting screen, waking, and night.
struct WallSettingsView: View {
    @Environment(WallController.self) private var wall
    @Environment(HomeStore.self) private var store

    private static let wakeClasses = ["motion": "Motion sensor", "occupancy": "Presence sensor", "door": "Door sensor", "opening": "Opening sensor", "garage": "Garage door sensor"]

    var body: some View {
        @Bindable var wall = wall
        let settings = wall.settings
        Form {
            Section {
                Toggle("Use this screen as a wall tablet", isOn: $wall.settings.enabled)
            } footer: {
                Text("Always on, dimmed at night, and resting on a clock. These settings stay on this device, so each tablet can behave differently.")
            }
            if settings.enabled {
                resting($wall.settings)
                waking($wall.settings)
                night($wall.settings)
                moments($wall.settings)
                if store.isDemo { tryIt }
            }
        }
        .navigationTitle("Wall tablet")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.default, value: settings.enabled)
    }

    // MARK: Resting screen

    @ViewBuilder private func resting(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        Section {
            FacePreview(settings: value, night: false)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            Labelled("Rest after", value.idleMinutes == 0 ? "Never" : "\(Int(value.idleMinutes)) min") {
                Slider(value: settings.idleMinutes, in: 0...30, step: 1)
            }
            Picker("Rest on", selection: settings.restOn) {
                ForEach(WallSettings.RestOn.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if value.restOn == .clock { clockOptions(settings) }
            if value.restOn == .photos {
                Picker("Photos from", selection: settings.frameSource) {
                    Text("Your photos").tag(WallSettings.PhotoSource.uploads)
                    Text("Immich album").tag(WallSettings.PhotoSource.immich)
                }
                Labelled("Each photo", "\(Int(value.frameSeconds)) s") { Slider(value: settings.frameSeconds, in: 10...120, step: 5) }
                Picker("Clock over photos", selection: settings.frameClock) {
                    Text("Lower left").tag(WallSettings.FrameClock.corner)
                    Text("Centre").tag(WallSettings.FrameClock.center)
                }
                Toggle("Photos at night too", isOn: settings.frameAtNight)
            }
            Button("Rest the screen now") { wall.rest() }
        } header: {
            Text("Resting screen")
        } footer: {
            Text(value.idleMinutes == 0 ? "It rests only when you choose Rest the screen now."
                 : value.restOn == .dark ? "A near-black screen. Moments still show over it."
                 : value.restOn == .photos ? "Add photos or connect an Immich album in Hearth on the web. \(value.frameAtNight ? "They drift by, with the time over them." : "Photos by day, with the time over them, and a clock at night.")"
                 : "What this screen shows when no one is using it. The backlight dims while it rests.")
        }
        if value.restOn == .photos && !value.frameAtNight {
            Section("Clock at night") { clockOptions(settings) }
        }
    }

    @ViewBuilder private func clockOptions(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let hands = value.clockFace == .analog || value.clockFace == .luxury
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(WallSettings.Face.allCases, id: \.self) { face in
                    Button { settings.wrappedValue.clockFace = face } label: {
                        VStack(spacing: 6) {
                            FacePreview(settings: value.showing(face), night: false, width: 132)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(value.clockFace == face ? Color.accentColor : .clear, lineWidth: 3))
                            Text(face.rawValue.capitalized).font(.footnote).foregroundStyle(value.clockFace == face ? .primary : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(value.clockFace == face ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
        }
        Swatches(title: value.clockFace == .luxury ? "Dial" : value.clockFace == .analog ? "Face" : "Colour",
                 palette: value.clockFace == .luxury ? WallPalette.dial : value.clockFace == .analog ? WallPalette.face : WallPalette.clock, settings: settings)
        DisclosureGroup("More clock options") {
            if value.clockFace == .digital {
                Picker("Digits", selection: settings.digitLayout) {
                    Text("Side by side").tag(WallSettings.DigitLayout.inline)
                    Text("Stacked").tag(WallSettings.DigitLayout.stacked)
                }
                Labelled("Size", "\(Int((value.digitScale * 100).rounded()))%") { Slider(value: settings.digitScale, in: 0.7...1.3, step: 0.05) }
            }
            if hands {
                HandSwatches(hand: settings.handColor)
                Picker("Seconds hand", selection: settings.secondHand) {
                    Text("Ticks").tag(WallSettings.SecondHand.tick)
                    Text("Sweeps").tag(WallSettings.SecondHand.smooth)
                    Text("None").tag(WallSettings.SecondHand.off)
                }
            }
            Labelled("Brightness by day", "\(Int((value.clockBrightness * 100).rounded()))%") { Slider(value: settings.clockBrightness, in: 0.15...1, step: 0.05) }
        }
    }

    // MARK: Waking

    @ViewBuilder private func waking(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        let sensors = (store.snapshot?.devices ?? []).compactMap { device -> (Device, String)? in
            guard case .binarySensor(let sensor) = device, let words = Self.wakeClasses[sensor.sensorClass] else { return nil }
            return (device, words)
        }
        Section {
            Picker("Keep the screen awake", selection: settings.keepAwake) {
                Text("Always").tag(WallSettings.KeepAwake.always)
                Text("While in use").tag(WallSettings.KeepAwake.inUse)
                Text("Never").tag(WallSettings.KeepAwake.never)
            }
            if value.keepAwake == .inUse {
                Labelled("Stay awake for", "\(Int(value.awakeMinutes)) min") { Slider(value: settings.awakeMinutes, in: 1...30, step: 1) }
            }
            Toggle("A doorbell ring wakes the screen", isOn: settings.doorbellCall)
        } header: {
            Text("Waking")
        } footer: {
            Text(value.keepAwake == .always ? "The screen stays on while Hearth is open. A touch, a door, lock, or garage changing, or a ring wakes it from rest."
                 : value.keepAwake == .inUse ? "Stays on while in use and after the doorbell or a door, lock, or garage change, then the tablet's Auto-Lock takes over."
                 : "The tablet's own Auto-Lock decides.")
        }
        if !sensors.isEmpty {
            Section {
                ForEach(sensors, id: \.0.id) { device, words in
                    Checkmark(title: device.name, detail: [device.room, words].compactMap(\.self).joined(separator: " · "), on: value.wakeSensors.contains(device.id)) {
                        settings.wrappedValue.wakeSensors.toggle(device.id)
                    }
                }
            } header: {
                Text("Wake when someone walks by")
            } footer: {
                Text("Tick the sensors near this screen.")
            }
        }
        Section {
            Toggle("Wake on approach", isOn: settings.wakeOnApproach)
        } footer: {
            Text("While the screen rests, the front camera looks twice a second for someone in front of it, and wakes for them. Nothing is recorded or sent, and the camera light stays on while it watches.")
        }
    }

    // MARK: At night

    @ViewBuilder private func night(_ settings: Binding<WallSettings>) -> some View {
        let value = settings.wrappedValue
        Section {
            DatePicker("From", selection: time(settings.dimFrom), displayedComponents: .hourAndMinute)
            DatePicker("Until", selection: time(settings.dimTo), displayedComponents: .hourAndMinute)
            FacePreview(settings: value.showing(value.clockFace), night: true)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            Toggle("Red at night", isOn: settings.nightRed)
            if value.nightRed {
                Labelled("Red brightness", "\(Int((value.redBrightness * 100).rounded()))%") { Slider(value: settings.redBrightness, in: 0.05...0.6, step: 0.05) }
            }
            Labelled("Dim the dashboard", "\(Int((value.dimLevel * 100).rounded()))%") { Slider(value: settings.dimLevel, in: 0...0.85, step: 0.05) }
        } header: {
            Text("At night")
        } footer: {
            Text(value.nightRed ? "The dashboard dims and the clock turns a dim red, to light the room as little as possible." : "The dashboard and the clock dim.")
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
        Section {
            Picker("Full-screen moments", selection: settings.moments) {
                Text("Every device").tag(WallSettings.Moments.all)
                Text("Chosen").tag(WallSettings.Moments.chosen)
                Text("Off").tag(WallSettings.Moments.off)
            }
            if value.moments != .off { Toggle("Also while the screen rests", isOn: settings.momentsResting) }
            if value.moments == .chosen {
                ForEach(devices) { device in
                    Checkmark(title: device.name, detail: [device.room, kinds[device.kind]].compactMap(\.self).joined(separator: " · "), on: value.momentDevices.contains(device.id)) {
                        settings.wrappedValue.momentDevices.toggle(device.id)
                    }
                }
            }
        } header: {
            Text("Full-screen moments")
        } footer: {
            Text((value.moments == .all ? "A light, lock, door, or garage changed elsewhere plays a short scene across the screen." : value.moments == .chosen ? "Only the devices ticked play a scene across the screen." : "Changes stay on their tiles.") + " A water leak always shows.")
        }
    }

    // MARK: Demo

    private var tryIt: some View {
        Section {
            Button("Motion in the hallway") { wall.simulate(.motion) }
            Button("A doorbell ring") { wall.simulate(.doorbell) }
            Button("The garage door, from another phone") { wall.simulate(.garage) }
            Button("A light, from another phone") { wall.simulate(.light) }
        } header: {
            Text("Try it")
        } footer: {
            Text("The screen rests, then four seconds later wakes or plays its moment as it would at home.")
        }
    }

    private func time(_ text: Binding<String>) -> Binding<Date> {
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

/// A slider or other control under its title, with the value it is set to on the right.
private struct Labelled<Control: View>: View {
    let title: String
    let value: String
    @ViewBuilder var control: Control

    init(_ title: String, _ value: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.value = value
        self.control = control()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: value)
            control
        }
    }
}

private struct Checkmark: View {
    let title: String
    let detail: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if on { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The clock colours as swatches in the chosen face's own tones, then the person's own colour.
private struct Swatches: View {
    let title: String
    let palette: [String: OKLCH]
    @Binding var settings: WallSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
            HStack(spacing: 10) {
                ForEach(WallPalette.names, id: \.self) { name in
                    Swatch(color: palette[name]!.color, chosen: settings.clockColor == name) { settings.clockColor = name }
                        .accessibilityLabel(name.capitalized)
                }
                ColorPicker("Your own colour", selection: Binding { Color(hex: settings.customColor) } set: { settings.customColor = WallPalette.hex($0); settings.clockColor = "custom" }, supportsOpacity: false)
                    .labelsHidden()
                    .overlay(Circle().stroke(Color.accentColor, lineWidth: settings.clockColor == "custom" ? 2.5 : 0).padding(-4))
            }
        }
    }
}

private struct HandSwatches: View {
    @Binding var hand: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hands")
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
                .overlay(Circle().stroke(chosen ? Color.accentColor : .clear, lineWidth: 2.5))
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
