import SwiftUI

/// Makes or changes a Hearth scene: the devices in it and how each is set when it runs. Locks only lock and doors only close.
struct SceneEditor: View {
    let scene: HearthScene?
    var created: (String) -> Void = { _ in }
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var icon: String
    @State private var chosen: [Chosen]
    @State private var error: String?
    @State private var saving = false
    @State private var deleting = false
    @State private var picking = false

    struct Chosen: Hashable {
        var deviceId: String
        var commands: [DeviceCommand]
    }

    private static let icons = ["clapperboard", "moon", "sun", "sparkles", "house", "tv", "bed", "coffee", "music", "star", "shield", "lock"]

    init(scene: HearthScene?, created: @escaping (String) -> Void = { _ in }) {
        self.scene = scene
        self.created = created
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
    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Movie night", text: $name)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(Self.icons, id: \.self) { option in
                            Button {
                                Haptics.tick()
                                icon = option
                            } label: {
                                Image(systemName: TileIcons.symbol(option))
                                    .font(.system(size: 17))
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .foregroundStyle(icon == option ? Color.tile("violet") : .secondary)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(icon == option ? Color.tile("violet").opacity(0.16) : Color.primary.opacity(0.05)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option)
                            .accessibilityAddTraits(icon == option ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    if chosen.isEmpty {
                        Text("Nothing yet. Add a device, then choose what it does.").foregroundStyle(.secondary)
                    }
                    ForEach($chosen, id: \.deviceId) { $item in
                        if let device = store.snapshot?.device(item.deviceId) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    Image(systemName: TileIcons.symbol(TileIcons.defaultStyle(device).icon)).frame(width: 30, height: 30).background(Circle().fill(Color.primary.opacity(0.07)))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(device.name).font(.body.weight(.medium))
                                        if let room = device.room { Text(room).font(.caption).foregroundStyle(.secondary) }
                                    }
                                }
                                SceneState(device: device, commands: $item.commands)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .onDelete { chosen.remove(atOffsets: $0) }
                    if !candidates.isEmpty {
                        Button("Add devices", systemImage: "plus") { picking = true }.accessibilityIdentifier("scene-add-devices")
                    }
                    if !chosen.isEmpty {
                        Button("Use current states", systemImage: "arrow.trianglehead.counterclockwise") {
                            Haptics.tap()
                            withAnimation(.smooth) { chosen = chosen.compactMap { item in store.snapshot?.device(item.deviceId).map { Chosen(deviceId: item.deviceId, commands: SceneState.capture($0)) } } }
                        }
                    }
                } header: {
                    Text(chosen.isEmpty ? "In this scene" : "In this scene · \(chosen.count)")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if !chosen.isEmpty { Text("Swipe a device to take it out.") }
                        if store.snapshot?.devices.contains(where: \.isHomeKit) == true { Text("Apple Home accessories run only on this device, so they cannot be in a Hearth scene.") }
                    }
                }
                if let error { Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) } }
                if let scene {
                    Section {
                        Button("Delete scene", role: .destructive) { deleting = true }
                            .frame(maxWidth: .infinity)
                            .confirmationDialog("Delete \(scene.name)?", isPresented: $deleting, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) { Task { await remove(scene) } }
                            }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(scene.map { "Edit \($0.name)" } ?? "New scene")
            .navigationBarTitleDisplayMode(.inline)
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

    private func save() async {
        saving = true
        defer { saving = false }
        let input = SceneInput(name: name, icon: icon, actions: chosen.flatMap { item in item.commands.map { SceneAction(deviceId: item.deviceId, command: $0) } })
        do {
            if let scene { try await store.perform("updateScene", .string(scene.id), JSONValue(input)) } else if let id = try await store.perform("createScene", JSONValue(input)) { created(id) }
            Haptics.success()
            dismiss()
        } catch {
            Haptics.error()
            withAnimation { self.error = error.localizedDescription }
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
                Section { IdentifyControls(identifier: identifier) }
                if !found.isEmpty {
                    Section("Identified") {
                        ForEach(found) { row($0) }
                    }
                }
                ForEach(rooms, id: \.0) { room, devices in
                    Section(room) {
                        ForEach(devices) { row($0) }
                    }
                }
            }
            .identifying(identifier, among: devices)
            .overlay { if shown.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or room")
            .navigationTitle("Add devices")
            .navigationBarTitleDisplayMode(.inline)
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
        Button {
            Haptics.tick()
            if picked.remove(device.id) == nil { picked.insert(device.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: TileIcons.symbol(TileIcons.defaultStyle(device).icon)).foregroundStyle(.secondary).frame(width: 26).accessibilityHidden(true)
                Text(device.name).foregroundStyle(.primary)
                Spacer()
                if picked.contains(device.id) { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(.tint) }
            }
            .contentShape(.rect)
        }
        .identifiedRow(identifier.isFlashing(device.id))
        .accessibilityAddTraits(picked.contains(device.id) ? .isSelected : [])
        .accessibilityIdentifier("scene-pick-\(device.id)")
    }
}

/// How one device is set when the scene runs, as `ActionControls` in `scene-editor.tsx`.
private struct SceneState: View {
    let device: Device
    @Binding var commands: [DeviceCommand]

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

    private var on: Bool { !commands.contains(.power(false)) }

    var body: some View {
        switch device {
        case .light(let e):
            let brightness = commands.lazy.compactMap { if case .brightness(let v) = $0 { v } else { nil } }.first ?? (e.brightness > 0 ? e.brightness : 100)
            let shade = commands.filter { if case .color = $0 { true } else if case .temperature = $0 { true } else { false } }
            onOff { next in next ? shade + [e.dimmable ? .brightness(brightness) : .power(true)] : [.power(false)] }
            if on && e.dimmable {
                RuleSlider(title: "Brightness", value: Binding(get: { brightness }, set: { commands = shade + [.brightness($0)] }), range: 1...100, step: 1) { "\(Int($0))%" }
            }
        case .fan(let e):
            let speed = commands.lazy.compactMap { if case .fanSpeed(let v) = $0 { v } else { nil } }.first ?? (e.speed > 0 ? e.speed : 50)
            onOff { next in !next ? [.power(false)] : e.adjustable ? [.fanSpeed(speed)] : [.power(true)] }
            if on && e.adjustable {
                RuleSlider(title: "Speed", value: Binding(get: { speed }, set: { commands = [.fanSpeed($0)] }), range: 1...100, step: 1) { "\(Int($0))%" }
            }
        case .switch:
            onOff(isOn: commands.contains(.power(true))) { [.power($0)] }
        case .thermostat(let e):
            let mode = commands.lazy.compactMap { if case .thermostatMode(let m) = $0 { m } else { nil } }.first ?? e.mode
            let target = commands.lazy.compactMap { if case .targetTemperature(let v) = $0 { v } else { nil } }.first ?? e.target ?? e.min
            Picker("Mode", selection: Binding(get: { mode }, set: { next in commands = next == "off" ? [.thermostatMode("off")] : [.thermostatMode(next), .targetTemperature(target)] })) {
                ForEach(e.modes, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0) }
            }
            .pickerStyle(.segmented)
            if mode != "off" {
                RuleSlider(title: "Temperature", value: Binding(get: { target }, set: { commands = [.thermostatMode(mode), .targetTemperature($0)] }), range: e.min...e.max, step: e.step) { "\(Temperature.format($0))°\(e.unit)" }
            }
        case .lock:
            Label("Locks. A scene can lock, but never unlock.", systemImage: "lock.shield").font(.footnote).foregroundStyle(.secondary)
        case .cover(let e) where Self.entry.contains(e.coverClass):
            Label("Closes. A scene can close it, but never open it.", systemImage: "lock.shield").font(.footnote).foregroundStyle(.secondary)
        case .cover(let e) where e.canSetPosition:
            let position = commands.lazy.compactMap { if case .coverPosition(let v) = $0 { v } else if case .cover(let a) = $0 { a == "open" ? 100 : 0 } else { nil } }.first ?? 0
            RuleSlider(title: "Open", value: Binding(get: { position }, set: { commands = [.coverPosition($0)] }), range: 0...100, step: 5) { $0 == 0 ? "Closed" : "\(Int($0))%" }
        case .cover:
            Picker("State", selection: Binding(get: { commands.contains(.cover("open")) ? "open" : "close" }, set: { commands = [.cover($0)] })) {
                Text("Open").tag("open")
                Text("Close").tag("close")
            }
            .pickerStyle(.segmented)
        default:
            EmptyView()
        }
    }

    private func onOff(isOn: Bool? = nil, _ build: @escaping (Bool) -> [DeviceCommand]) -> some View {
        Picker("\(device.name) in this scene", selection: Binding(get: { isOn ?? on }, set: { commands = build($0) })) {
            Text("On").tag(true)
            Text("Off").tag(false)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier("scene-power-\(device.id)")
    }
}

struct RuleSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) { Text(format(value)).monospacedDigit().contentTransition(.numericText(value: value)) }
            Slider(value: $value, in: range, step: step)
        }
    }
}
