import SwiftUI

/// Makes or changes a Hearth scene: a name, the devices in it and how each is set when it runs, with the icon and capturing
/// current states folded under Options. Locks only lock and doors only close. Present it in a sheet with `scene: nil` to
/// create one; `onCreated` gets the new scene's id once the server has saved it.
struct SceneEditor: View {
    let scene: HearthScene?
    var onCreated: ((String) -> Void)?
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var icon: String
    @State private var chosen: [Chosen]
    @State private var error: String?
    @State private var saving = false
    @State private var picking = false
    @State private var options = false

    struct Chosen: Hashable {
        var deviceId: String
        var commands: [DeviceCommand]
    }

    private static let icons = ["clapperboard", "moon", "sun", "sparkles", "house", "tv", "bed", "coffee", "music", "star", "shield", "lock"]

    init(scene: HearthScene? = nil, onCreated: ((String) -> Void)? = nil) {
        self.scene = scene
        self.onCreated = onCreated
        _name = State(initialValue: scene?.name ?? "")
        _icon = State(initialValue: scene?.icon ?? "clapperboard")
        var grouped: [Chosen] = []
        for action in scene?.actions ?? [] {
            guard let command = action.command else { continue }
            if let index = grouped.firstIndex(where: { $0.deviceId == action.deviceId }) { grouped[index].commands.append(command) } else { grouped.append(Chosen(deviceId: action.deviceId, commands: [command])) }
        }
        _chosen = State(initialValue: grouped)
    }

    private var candidates: [Device] { (store.snapshot?.devices ?? []).filter { $0.available && !$0.isHomeKit && !SceneState.capture($0).isEmpty } }
    private var guarded: Bool { chosen.contains { store.snapshot?.device($0.deviceId).map(SceneState.guarded) == true } }

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    TextField("Movie night", text: $name).textInputAutocapitalization(.words)
                } header: {
                    GlassHeader("Name")
                }
                Section {
                    ForEach($chosen, id: \.deviceId) { $item in
                        if let device = store.snapshot?.device(item.deviceId) { SceneDeviceRow(device: device, commands: $item.commands) }
                    }
                    .onDelete { offsets in withAnimation(.smooth) { chosen.remove(atOffsets: offsets) } }
                    if !candidates.isEmpty {
                        AddRow(title: chosen.isEmpty ? "Add Devices" : "Add or Remove Devices") { picking = true }.accessibilityIdentifier("scene-add-devices")
                    }
                } header: {
                    GlassHeader("Devices")
                } footer: {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        if guarded { GlassFooter("A scene can lock and close, but never unlock or open.") }
                        if store.snapshot?.devices.contains(where: \.isHomeKit) == true { GlassFooter("Apple Home accessories can’t be in a Hearth scene.") }
                    }
                }
                Section {
                    MoreRow(title: "Options", symbol: "slider.horizontal.3", isOpen: $options)
                    if options {
                        IconChoice(icons: Self.icons, icon: $icon)
                        if !chosen.isEmpty {
                            Button { capture() } label: { Label("Use Current States", systemImage: "arrow.counterclockwise") }.foregroundStyle(.primary)
                        }
                    }
                }
                if let error { Section { Label(error, systemImage: "exclamationmark.circle") } }
                if let scene {
                    Section {
                        DestructiveButton(title: "Delete Scene", question: "Delete \(scene.name)?", confirm: "Delete") { await remove(scene) }
                    }
                }
            }
            .labelStyle(OutlineLabel())
            .listSectionSpacing(Space.l)
            .contentMargins(.top, Space.xxs, for: .scrollContent)
            .calmChange(chosen)
            .calmChange(options)
            .scrollDismissesKeyboard(.interactively)
            .glassTitle(scene?.name ?? "New Scene")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { Task { await save() } } label: { Text(scene == nil ? "Create" : "Save") }
                        .disabled(saving || chosen.isEmpty || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
        .presentationSizing(.page)
        .sheet(isPresented: $picking) {
            SceneDevicePicker(devices: candidates, included: Set(chosen.map(\.deviceId))) { picked in
                withAnimation(.smooth) {
                    chosen.removeAll { !picked.contains($0.deviceId) }
                    let have = Set(chosen.map(\.deviceId))
                    chosen += candidates.filter { picked.contains($0.id) && !have.contains($0.id) }.map { Chosen(deviceId: $0.id, commands: SceneState.capture($0)) }
                }
            }
        }
    }

    private func capture() {
        Haptics.tap()
        chosen = chosen.compactMap { item in store.snapshot?.device(item.deviceId).map { Chosen(deviceId: item.deviceId, commands: SceneState.capture($0)) } }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let input = SceneInput(name: name.trimmingCharacters(in: .whitespaces), icon: icon, actions: chosen.flatMap { item in item.commands.map { SceneAction(deviceId: item.deviceId, command: $0) } })
        do {
            if let scene { try await store.perform("updateScene", .string(scene.id), JSONValue(input)) } else if let id = try await store.perform("createScene", JSONValue(input)) { onCreated?(id) }
            Haptics.success()
            dismiss()
        } catch {
            Haptics.error()
            self.error = error.localizedDescription
        }
    }

    private func remove(_ scene: HearthScene) async {
        do {
            try await store.perform("deleteScene", .string(scene.id))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// A device in a scene: its name and room with how it is set on the right, and its level under it when it has one.
private struct SceneDeviceRow: View {
    let device: Device
    @Binding var commands: [DeviceCommand]
    @ScaledMetric(relativeTo: .body) private var column = 28.0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.s) {
                Image(systemName: TileIcons.symbol(TileIcons.defaultStyle(device).icon)).foregroundStyle(.secondary).frame(width: column).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name).lineLimit(1)
                    if let room = device.room { Text(room).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer(minLength: Space.xs)
                SceneState(device: device, commands: $commands, part: .setting)
            }
            SceneState(device: device, commands: $commands, part: .level).padding(.leading, column + Space.s)
        }
        .padding(.vertical, Space.xxs)
    }
}

/// The icon a scene shows on its tile, as a row of quiet symbols with the chosen one in a soft well.
private struct IconChoice: View {
    let icons: [String]
    @Binding var icon: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xxs), count: 6), spacing: Space.xxs) {
            ForEach(icons, id: \.self) { option in
                let picked = icon == option
                Button { Haptics.tick(); icon = option } label: {
                    Image(systemName: TileIcons.symbol(option))
                        .font(.body)
                        .foregroundStyle(picked ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Circle().fill(SettingsInk.well).frame(width: 40, height: 40).opacity(picked ? 1 : 0))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        .animation(Motion.snappy, value: icon)
    }
}

/// The devices a scene can set, by room and searchable, ticked on and off together.
private struct SceneDevicePicker: View {
    let devices: [Device]
    let done: (Set<String>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>
    @State private var query = ""
    @State private var identifier = DeviceIdentifier()

    init(devices: [Device], included: Set<String>, done: @escaping (Set<String>) -> Void) {
        self.devices = devices
        self.done = done
        _picked = State(initialValue: included)
    }

    private var shown: [Device] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? devices : devices.filter { $0.name.localizedStandardContains(words) || ($0.room ?? "").localizedStandardContains(words) }
    }

    var body: some View {
        let shown = shown
        let found = identifier.identified(shown)
        let rooms = Dictionary(grouping: shown.filter { !identifier.found.contains($0.id) }) { $0.room ?? "Other" }.sorted { $0.key < $1.key }.map { ($0.key, $0.value.sorted { $0.name < $1.name }) }
        NavigationStack {
            List {
                Section { IdentifyControls(identifier: identifier) }.glassRows()
                if !found.isEmpty {
                    Section("Identified") { ForEach(found) { row($0) } }.glassRows()
                }
                ForEach(rooms, id: \.0) { room, devices in
                    Section(room) { ForEach(devices) { row($0) } }.glassRows()
                }
            }
            .glassBackdrop()
            .identifying(identifier, among: devices)
            .overlay { if shown.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or room")
            .glassTitle(picked.isEmpty ? "Devices" : "\(picked.count) Selected")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        done(picked)
                        dismiss()
                    }
                    .accessibilityIdentifier("scene-devices-done")
                }
            }
        }
    }

    private func row(_ device: Device) -> some View {
        let on = picked.contains(device.id)
        return Button {
            Haptics.tick()
            if picked.remove(device.id) == nil { picked.insert(device.id) }
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: TileIcons.symbol(TileIcons.defaultStyle(device).icon)).foregroundStyle(.secondary).frame(width: 28).accessibilityHidden(true)
                Text(device.name).foregroundStyle(.primary)
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .identifiedRow(identifier.isFlashing(device.id), background: .clear)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("scene-pick-\(device.id)")
    }
}

/// How one device is set when the scene runs, as `ActionControls` in `scene-editor.tsx`: the setting beside its name, and
/// the level under it.
private struct SceneState: View {
    enum Part { case setting, level }

    let device: Device
    @Binding var commands: [DeviceCommand]
    let part: Part

    private static let entry: Set<String> = ["garage", "door", "gate"]

    /// Ports `captureState`: the commands that recreate a device as it is now.
    static func capture(_ device: Device) -> [DeviceCommand] {
        switch device {
        case .light(let e):
            guard e.on else { return [.power(false)] }
            let shade: [DeviceCommand] = e.colorMode == "color" ? e.color.map { [.color(hue: $0.hue, saturation: $0.saturation)] } ?? []
                : e.colorMode == "white" ? e.temperature.map { [.temperature(kelvin: $0)] } ?? [] : []
            return shade + [e.dimmable ? .brightness(e.brightness) : .power(true)]
        case .fan(let e): return e.on && e.adjustable ? [.fanSpeed(e.speed)] : [.power(e.on)]
        case .switch(let e): return [.power(e.on)]
        case .thermostat(let e): return e.mode == "off" || e.target == nil ? [.thermostatMode(e.mode)] : [.thermostatMode(e.mode), .targetTemperature(e.target ?? e.min)]
        case .lock: return [.lock(true)]
        case .cover(let e): return !entry.contains(e.coverClass) && e.canSetPosition && e.position != nil ? [.coverPosition(e.position ?? 0)] : [.cover("close")]
        default: return []
        }
    }

    /// A lock or an entry a scene may only secure.
    static func guarded(_ device: Device) -> Bool {
        switch device {
        case .lock: true
        case .cover(let e): entry.contains(e.coverClass)
        default: false
        }
    }

    private var on: Bool { !commands.contains(.power(false)) }

    var body: some View {
        switch part {
        case .setting: setting
        case .level: level
        }
    }

    @ViewBuilder private var setting: some View {
        switch device {
        case .light(let e):
            let shade = commands.filter { if case .color = $0 { true } else if case .temperature = $0 { true } else { false } }
            onOff { next in next ? shade + [e.dimmable ? .brightness(brightness(e)) : .power(true)] : [.power(false)] }
        case .fan(let e):
            onOff { next in !next ? [.power(false)] : e.adjustable ? [.fanSpeed(speed(e))] : [.power(true)] }
        case .switch:
            onOff(isOn: commands.contains(.power(true))) { [.power($0)] }
        case .thermostat(let e):
            let mode = mode(e)
            Picker("Mode", selection: Binding(get: { mode }, set: { next in Haptics.tick(); commands = next == "off" ? [.thermostatMode("off")] : [.thermostatMode(next), .targetTemperature(target(e))] })) {
                ForEach(e.modes, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        case .lock:
            Text("Locks").foregroundStyle(.secondary)
        case .cover(let e) where Self.entry.contains(e.coverClass):
            Text("Closes").foregroundStyle(.secondary)
        case .cover(let e) where e.canSetPosition:
            let position = position
            Text(position == 0 ? "Closed" : "\(Int(position))% open").foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText(value: position))
        case .cover:
            Picker("State", selection: Binding(get: { commands.contains(.cover("open")) ? "open" : "close" }, set: { Haptics.tick(); commands = [.cover($0)] })) {
                Text("Open").tag("open")
                Text("Closed").tag("close")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var level: some View {
        switch device {
        case .light(let e) where on && e.dimmable:
            let shade = commands.filter { if case .color = $0 { true } else if case .temperature = $0 { true } else { false } }
            SceneLevel(title: "Brightness", value: Binding(get: { brightness(e) }, set: { commands = shade + [.brightness($0)] }), range: 1...100, step: 1) { "\(Int($0))%" }
        case .fan(let e) where on && e.adjustable:
            SceneLevel(title: "Speed", value: Binding(get: { speed(e) }, set: { commands = [.fanSpeed($0)] }), range: 1...100, step: 1) { "\(Int($0))%" }
        case .thermostat(let e) where mode(e) != "off":
            let mode = mode(e)
            SceneLevel(title: "Temperature", value: Binding(get: { target(e) }, set: { commands = [.thermostatMode(mode), .targetTemperature($0)] }), range: e.min...e.max, step: e.step) { "\(Temperature.format($0))°" }
        case .cover(let e) where !Self.entry.contains(e.coverClass) && e.canSetPosition:
            SceneLevel(title: "Open", value: Binding(get: { position }, set: { commands = [.coverPosition($0)] }), range: 0...100, step: 5) { "\(Int($0))%" }
        default:
            EmptyView()
        }
    }

    private func brightness(_ e: Entity<Light>) -> Double { commands.lazy.compactMap { if case .brightness(let v) = $0 { v } else { nil } }.first ?? (e.brightness > 0 ? e.brightness : 100) }
    private func speed(_ e: Entity<Fan>) -> Double { commands.lazy.compactMap { if case .fanSpeed(let v) = $0 { v } else { nil } }.first ?? (e.speed > 0 ? e.speed : 50) }
    private func mode(_ e: Entity<Thermostat>) -> String { commands.lazy.compactMap { if case .thermostatMode(let m) = $0 { m } else { nil } }.first ?? e.mode }
    private func target(_ e: Entity<Thermostat>) -> Double { commands.lazy.compactMap { if case .targetTemperature(let v) = $0 { v } else { nil } }.first ?? e.target ?? e.min }
    private var position: Double { commands.lazy.compactMap { if case .coverPosition(let v) = $0 { v } else if case .cover(let a) = $0 { a == "open" ? 100 : 0 } else { nil } }.first ?? 0 }

    private func onOff(isOn: Bool? = nil, _ build: @escaping (Bool) -> [DeviceCommand]) -> some View {
        Picker("\(device.name) in this scene", selection: Binding(get: { isOn ?? on }, set: { Haptics.tick(); commands = build($0) })) {
            Text("On").tag(true)
            Text("Off").tag(false)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 112)
        .accessibilityIdentifier("scene-power-\(device.id)")
    }
}

/// A level as a slider with its value at the end, named for VoiceOver.
private struct SceneLevel: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String
    @ScaledMetric(relativeTo: .subheadline) private var width = 48.0

    var body: some View {
        HStack(spacing: Space.s) {
            Slider(value: $value, in: range, step: step).accessibilityLabel(title).accessibilityValue(format(value))
            Text(format(value)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText(value: value)).frame(width: width, alignment: .trailing)
        }
    }
}
