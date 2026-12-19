import SwiftUI

/// Makes or changes a Hearth scene as the Home app does: its icon and name, the devices in it as tiles showing how each is
/// set when it runs, and a way to try it before saving. Locks only lock and doors only close. Present it in a sheet with
/// `scene: nil` to create one; `onCreated` gets the new scene's id once the server has saved it.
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
    @State private var choosingIcon = false
    @State private var adjusting: Adjusting?
    @State private var testing = false
    @State private var tested: String?

    struct Chosen: Hashable {
        var deviceId: String
        var commands: [DeviceCommand]
    }

    private struct Adjusting: Identifiable {
        let id: String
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

    private var candidates: [Device] { (store.snapshot?.devices ?? []).filter { $0.available && !$0.isHomeKit && !SceneSetting.capture($0).isEmpty } }
    private var guarded: Bool { chosen.contains { store.snapshot?.device($0.deviceId).map(SceneSetting.guarded) == true } }
    private var placed: [(device: Device, index: Int)] { chosen.indices.compactMap { index in store.snapshot?.device(chosen[index].deviceId).map { ($0, index) } } }

    var body: some View {
        NavigationStack {
            Form {
                Section { identity }
                devicesSections
                if !chosen.isEmpty {
                    Section {
                        Button { Task { await test() } } label: {
                            HStack {
                                Text(testing ? "Testing…" : "Test This Scene")
                                Spacer()
                                if testing { ProgressView() }
                            }
                        }
                        .disabled(testing)
                        .accessibilityIdentifier("scene-test")
                        Button("Use Current States") { capture() }
                    } footer: {
                        if let tested { Text(tested) }
                    }
                }
                if let error { Section { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red) } }
                if let scene {
                    Section {
                        DestructiveButton(title: "Delete Scene", question: "Delete \(scene.name)?", confirm: "Delete") { await remove(scene) }
                    }
                }
            }
            .calmChange(chosen)
            .calmChange(tested)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(scene == nil ? "New Scene" : "Edit Scene")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $choosingIcon) { IconPage(icons: Self.icons, icon: $icon) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { Task { await save() } } label: { Text("Done") }
                        .disabled(saving || chosen.isEmpty || name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("saveScene")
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
                    chosen += candidates.filter { picked.contains($0.id) && !have.contains($0.id) }.map { Chosen(deviceId: $0.id, commands: SceneSetting.capture($0)) }
                }
            }
        }
        .sheet(item: $adjusting) { item in
            if let index = chosen.firstIndex(where: { $0.deviceId == item.id }), let device = store.snapshot?.device(item.id) {
                SceneDeviceSheet(device: device, commands: $chosen[index].commands) {
                    adjusting = nil
                    withAnimation(.smooth) { chosen.removeAll { $0.deviceId == item.id } }
                }
            }
        }
    }

    /// The scene's icon, which opens the icon choices, beside its name.
    private var identity: some View {
        HStack(spacing: Space.m) {
            Button { choosingIcon = true } label: {
                Image(systemName: TileIcons.symbol(icon))
                    .font(.title2)
                    .foregroundStyle(Color.tile("violet"))
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(Color(.tertiarySystemFill)))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Icon")
            .accessibilityHint("Chooses the scene’s icon")
            .accessibilityIdentifier("scene-icon")
            TextField("Scene name", text: $name)
                .font(.title3.weight(.medium))
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .accessibilityIdentifier("sceneName")
        }
        .padding(.vertical, Space.xxs)
    }

    @ViewBuilder private var devicesSections: some View {
        let notes = VStack(alignment: .leading, spacing: Space.xxs) {
            if guarded { Text("A scene can lock and close, but never unlock or open.") }
            if store.snapshot?.devices.contains(where: \.isHomeKit) == true { Text("Apple Home accessories can’t be in a Hearth scene.") }
        }
        let add = AddRow(title: chosen.isEmpty ? "Add Devices" : "Add or Remove Devices") { picking = true }
            .disabled(candidates.isEmpty)
            .accessibilityIdentifier("scene-add-devices")
        if chosen.isEmpty {
            Section { add } header: { Text("Devices") } footer: { notes }
        } else {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Space.xs)], spacing: Space.xs) {
                    ForEach(placed, id: \.device.id) { device, index in
                        SceneDeviceTile(device: device, commands: $chosen[index].commands) { adjusting = Adjusting(id: device.id) }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } header: {
                Text("Devices")
            } footer: {
                Text("Tap a device to switch it on or off in this scene. Touch and hold for more.")
            }
            Section { add } footer: { notes }
        }
    }

    private func capture() {
        Haptics.tap()
        chosen = chosen.compactMap { item in store.snapshot?.device(item.deviceId).map { Chosen(deviceId: item.deviceId, commands: SceneSetting.capture($0)) } }
    }

    /// Sets each device as the scene would, without saving it, and says which did not respond.
    private func test() async {
        Haptics.tap()
        testing = true
        tested = nil
        defer { testing = false }
        let targets = placed.map { item in (item.device, chosen[item.index].commands.filter { !item.device.isSensitive($0) }) }
        let failed = await withTaskGroup(of: String?.self) { group in
            for (device, commands) in targets {
                group.addTask {
                    do {
                        for command in commands { try await store.send(device, command) }
                        return nil
                    } catch {
                        return device.name
                    }
                }
            }
            var names: [String] = []
            for await name in group { if let name { names.append(name) } }
            return names.sorted()
        }
        if failed.isEmpty {
            Haptics.success()
            tested = "Every device is set as this scene sets it."
        } else {
            Haptics.error()
            tested = "\(ListFormatter.localizedString(byJoining: failed)) did not respond."
        }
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

/// A device in a scene as the Home app shows it: its icon, name and how the scene sets it, bright when the scene turns it on.
/// A tap switches it on or off where it can be; a hold, or a tap on one that cannot, opens the rest of its settings.
private struct SceneDeviceTile: View {
    let device: Device
    @Binding var commands: [DeviceCommand]
    let adjust: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let setting = SceneSetting(device: device, commands: commands)
        let active = setting.active
        let style = TileIcons.defaultStyle(device)
        VStack(alignment: .leading, spacing: 0) {
            let tint = Color.tile(style.color)
            Image(systemName: TileIcons.symbol(style.icon))
                .font(.title3)
                .symbolVariant(active ? .fill : .none)
                .foregroundStyle(active ? tint.mix(with: .black, by: 0.35) : Color.secondary)
                .frame(width: 38, height: 38)
                .background(Circle().fill(active ? tint.opacity(0.24) : Color.primary.opacity(0.08)))
            Spacer(minLength: Space.xs)
            Text(device.name).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
            Text(setting.words).font(.footnote).foregroundStyle(active ? Color.black.opacity(0.55) : Color.secondary).lineLimit(1).contentTransition(.numericText())
        }
        .foregroundStyle(active ? Color.black : Color.primary)
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(fill(active)))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture(perform: tap)
        .onLongPressGesture(minimumDuration: 0.4) {
            Haptics.tap()
            adjust()
        }
        .animation(Motion.reduced(Motion.snappy), value: active)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(device.name)
        .accessibilityValue(setting.words)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, tap)
        .accessibilityAction(named: "More Settings", adjust)
        .accessibilityIdentifier("scene-tile-\(device.id)")
    }

    private func fill(_ active: Bool) -> Color {
        if active { return scheme == .dark ? Color(white: 0.92) : .white }
        return scheme == .dark ? Color(.secondarySystemGroupedBackground) : Color(.systemGray5)
    }

    private func tap() {
        guard let next = SceneSetting(device: device, commands: commands).toggled else { return adjust() }
        Haptics.tick()
        commands = next
    }
}

/// One device's settings in a scene, a sheet over the editor: how it is set and its level, and taking it out of the scene.
private struct SceneDeviceSheet: View {
    let device: Device
    @Binding var commands: [DeviceCommand]
    let remove: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SceneState(device: device, commands: $commands, part: .setting)
                    SceneState(device: device, commands: $commands, part: .level)
                } footer: {
                    if SceneSetting.guarded(device) { Text("A scene can lock and close, but never unlock or open.") }
                }
                Section {
                    Button("Remove from Scene", role: .destructive, action: remove).accessibilityIdentifier("scene-remove-device")
                }
            }
            .calmChange(commands)
            .navigationTitle(device.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { dismiss() }.accessibilityIdentifier("scene-device-done") }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color(.systemGroupedBackground))
    }
}

/// The icons a scene can wear, as a page of symbols with the chosen one ringed in its colour.
private struct IconPage: View {
    let icons: [String]
    @Binding var icon: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: 4), spacing: Space.s) {
                    ForEach(icons, id: \.self) { option in
                        let picked = icon == option
                        Button {
                            Haptics.tick()
                            icon = option
                            dismiss()
                        } label: {
                            Image(systemName: TileIcons.symbol(option))
                                .font(.title2)
                                .foregroundStyle(picked ? Color.tile("violet") : Color.primary)
                                .frame(width: 60, height: 60)
                                .background(Circle().fill(Color(.tertiarySystemFill)))
                                .overlay { if picked { Circle().strokeBorder(Color.tile("violet"), lineWidth: 2) } }
                                .frame(maxWidth: .infinity)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option)
                        .accessibilityAddTraits(picked ? .isSelected : [])
                    }
                }
                .padding(.vertical, Space.xs)
            }
        }
        .navigationTitle("Icon")
        .navigationBarTitleDisplayMode(.inline)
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
                    Section("Identified") { ForEach(found) { row($0) } }
                }
                ForEach(rooms, id: \.0) { room, devices in
                    Section(room) { ForEach(devices) { row($0) } }
                }
            }
            .identifying(identifier, among: devices)
            .overlay { if shown.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or room")
            .navigationTitle(picked.isEmpty ? "Devices" : "\(picked.count) Selected")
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
        .identifiedRow(identifier.isFlashing(device.id))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("scene-pick-\(device.id)")
    }
}

/// How a scene sets one device, read from and written to its commands, as `ActionControls` in `scene-editor.tsx`.
struct SceneSetting {
    let device: Device
    let commands: [DeviceCommand]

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
        case .cover(let e): isEntry(e)
        default: false
        }
    }

    static func isEntry(_ cover: Entity<Cover>) -> Bool { entry.contains(cover.coverClass) }

    var on: Bool { !commands.contains(.power(false)) }
    var shade: [DeviceCommand] { commands.filter { if case .color = $0 { true } else if case .temperature = $0 { true } else { false } } }

    func brightness(_ e: Entity<Light>) -> Double { commands.lazy.compactMap { if case .brightness(let v) = $0 { v } else { nil } }.first ?? (e.brightness > 0 ? e.brightness : 100) }
    func speed(_ e: Entity<Fan>) -> Double { commands.lazy.compactMap { if case .fanSpeed(let v) = $0 { v } else { nil } }.first ?? (e.speed > 0 ? e.speed : 50) }
    func mode(_ e: Entity<Thermostat>) -> String { commands.lazy.compactMap { if case .thermostatMode(let m) = $0 { m } else { nil } }.first ?? e.mode }
    func target(_ e: Entity<Thermostat>) -> Double { commands.lazy.compactMap { if case .targetTemperature(let v) = $0 { v } else { nil } }.first ?? e.target ?? e.min }
    var position: Double { commands.lazy.compactMap { if case .coverPosition(let v) = $0 { v } else if case .cover(let a) = $0 { a == "open" ? 100 : 0 } else { nil } }.first ?? 0 }

    /// The commands that switch the device on or off, keeping a light's shade and level.
    func turned(_ next: Bool) -> [DeviceCommand] {
        switch device {
        case .light(let e): next ? shade + [e.dimmable ? .brightness(brightness(e)) : .power(true)] : [.power(false)]
        case .fan(let e): !next ? [.power(false)] : e.adjustable ? [.fanSpeed(speed(e))] : [.power(true)]
        default: [.power(next)]
        }
    }

    /// The commands with the device switched the other way, for a device a scene can turn on and off.
    var toggled: [DeviceCommand]? {
        switch device {
        case .light, .fan: turned(!on)
        case .switch: turned(!commands.contains(.power(true)))
        default: nil
        }
    }

    /// Whether the scene leaves the device on or open, which its tile shows bright.
    var active: Bool {
        switch device {
        case .light, .fan: on
        case .switch: commands.contains(.power(true))
        case .thermostat(let e): mode(e) != "off"
        case .cover(let e): !Self.isEntry(e) && position > 0
        default: false
        }
    }

    /// How the device is set, in a word or two under its name.
    var words: String {
        switch device {
        case .light(let e): !on ? "Off" : e.dimmable ? "\(Int(brightness(e)))%" : "On"
        case .fan(let e): !on ? "Off" : e.adjustable ? "\(Int(speed(e)))%" : "On"
        case .switch: commands.contains(.power(true)) ? "On" : "Off"
        case .thermostat(let e): mode(e) == "off" ? "Off" : "\(mode(e).replacingOccurrences(of: "_", with: " ").capitalized) \(Temperature.format(target(e)))°"
        case .lock: "Locks"
        case .cover(let e) where Self.isEntry(e): "Closes"
        case .cover: position == 0 ? "Closed" : position == 100 ? "Open" : "\(Int(position))% open"
        default: ""
        }
    }
}

/// One part of a device's settings in a scene: how it is set, or the level under it.
private struct SceneState: View {
    enum Part { case setting, level }

    let device: Device
    @Binding var commands: [DeviceCommand]
    let part: Part

    private var setting: SceneSetting { SceneSetting(device: device, commands: commands) }

    var body: some View {
        switch part {
        case .setting: settingRow
        case .level: level
        }
    }

    @ViewBuilder private var settingRow: some View {
        switch device {
        case .light, .fan:
            onOff(isOn: setting.on) { setting.turned($0) }
        case .switch:
            onOff(isOn: commands.contains(.power(true))) { [.power($0)] }
        case .thermostat(let e):
            let mode = setting.mode(e)
            Picker("Mode", selection: Binding(get: { mode }, set: { next in Haptics.tick(); commands = next == "off" ? [.thermostatMode("off")] : [.thermostatMode(next), .targetTemperature(setting.target(e))] })) {
                ForEach(e.modes, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0) }
            }
        case .lock:
            LabeledContent("In This Scene", value: "Locks")
        case .cover(let e) where SceneSetting.isEntry(e):
            LabeledContent("In This Scene", value: "Closes")
        case .cover(let e) where e.canSetPosition:
            EmptyView()
        case .cover:
            LabeledContent("In This Scene") {
                Picker("State", selection: Binding(get: { commands.contains(.cover("open")) ? "open" : "close" }, set: { Haptics.tick(); commands = [.cover($0)] })) {
                    Text("Open").tag("open")
                    Text("Closed").tag("close")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var level: some View {
        switch device {
        case .light(let e) where setting.on && e.dimmable:
            let shade = setting.shade
            SceneLevel(title: "Brightness", value: Binding(get: { setting.brightness(e) }, set: { commands = shade + [.brightness($0)] }), range: 1...100, step: 1) { "\(Int($0))%" }
        case .fan(let e) where setting.on && e.adjustable:
            SceneLevel(title: "Speed", value: Binding(get: { setting.speed(e) }, set: { commands = [.fanSpeed($0)] }), range: 1...100, step: 1) { "\(Int($0))%" }
        case .thermostat(let e) where setting.mode(e) != "off":
            let mode = setting.mode(e)
            SceneLevel(title: "Temperature", value: Binding(get: { setting.target(e) }, set: { commands = [.thermostatMode(mode), .targetTemperature($0)] }), range: e.min...e.max, step: e.step) { "\(Temperature.format($0))°" }
        case .cover(let e) where !SceneSetting.isEntry(e) && e.canSetPosition:
            SceneLevel(title: "Open", value: Binding(get: { setting.position }, set: { commands = [.coverPosition($0)] }), range: 0...100, step: 5) { "\(Int($0))%" }
        default:
            EmptyView()
        }
    }

    private func onOff(isOn: Bool, _ build: @escaping (Bool) -> [DeviceCommand]) -> some View {
        LabeledContent("In This Scene") {
            Picker("\(device.name) in this scene", selection: Binding(get: { isOn }, set: { Haptics.tick(); commands = build($0) })) {
                Text("On").tag(true)
                Text("Off").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 112)
            .accessibilityIdentifier("scene-power-\(device.id)")
        }
    }
}

/// A level as its name and value over a slider, named for VoiceOver.
private struct SceneLevel: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            LabeledContent(title) { Text(format(value)).monospacedDigit().contentTransition(.numericText(value: value)) }
            Slider(value: $value, in: range, step: step).accessibilityLabel(title).accessibilityValue(format(value))
        }
        .padding(.vertical, Space.xxs)
    }
}
