import SwiftUI

/// Makes or changes a Hearth scene as the Home app does: its icon, colour and name, the devices in it as tiles showing how
/// each is set when it runs, and a way to try it before saving. Locks only lock and doors only close. Apple Home devices are
/// kept as links other devices can match and are set by the app that runs the scene, since the server cannot reach them.
/// Present it in a sheet with `scene: nil` to create one; `onCreated` gets the new scene's id once the server has saved it.
struct SceneEditor: View {
    let scene: HearthScene?
    var onCreated: ((String) -> Void)?
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var icon: String
    @State private var color: String
    @State private var chosen: [Chosen]
    @State private var error: String?
    @State private var saving = false
    @State private var picking = false
    @State private var choosingIcon = false
    @State private var adjusting: Adjusting?
    @State private var testing = false
    @State private var tested: String?

    /// A device in the scene, by the id or Apple Home link it is saved under.
    struct Chosen: Hashable {
        var deviceId: String
        var commands: [DeviceCommand]
    }

    private struct Adjusting: Identifiable {
        let id: String
    }

    static var here: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    init(scene: HearthScene? = nil, onCreated: ((String) -> Void)? = nil) {
        self.scene = scene
        self.onCreated = onCreated
        _name = State(initialValue: scene?.name ?? "")
        _icon = State(initialValue: scene?.icon ?? HearthScene.defaultIcon)
        _color = State(initialValue: scene?.color ?? HearthScene.defaultColor)
        var grouped: [Chosen] = []
        for action in scene?.actions ?? [] {
            guard let command = action.command else { continue }
            if let index = grouped.firstIndex(where: { $0.deviceId == action.deviceId }) { grouped[index].commands.append(command) } else { grouped.append(Chosen(deviceId: action.deviceId, commands: [command])) }
        }
        _chosen = State(initialValue: grouped)
    }

    /// Every device a scene can set, offline ones and this device's Apple Home ones too.
    private var candidates: [Device] { (store.snapshot?.devices ?? []).filter { !SceneSetting.capture($0).isEmpty } }
    private var guarded: Bool { placed.contains { SceneSetting.guarded($0.device) } }
    private var placed: [(device: Device, index: Int)] { chosen.indices.compactMap { index in device(chosen[index].deviceId).map { ($0, index) } } }
    private var unreachable: Int { chosen.filter { Device.isHomeKit($0.deviceId) && device($0.deviceId) == nil }.count }

    /// The device a saved id stands for here, matching an Apple Home link made on another device to this one's accessory.
    private func device(_ id: String) -> Device? {
        if let device = store.snapshot?.device(id) { return device }
        guard Device.isHomeKit(id), let local = store.homeKit?.resolve(id, label: nil) else { return nil }
        return store.snapshot?.device(local)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { identity.listRowInsets(.vertical, 0) }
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
            .navigationDestination(isPresented: $choosingIcon) { IconStylePage(icon: Binding(get: { icon }, set: { icon = $0 ?? icon }), color: $color) }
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
            SceneDevicePicker(devices: candidates, rooms: store.snapshot?.rooms ?? [], included: Set(placed.map(\.device.id))) { picked in
                withAnimation(.smooth) {
                    chosen.removeAll { item in device(item.deviceId).map { !picked.contains($0.id) } ?? false }
                    let have = Set(placed.map(\.device.id))
                    chosen += candidates.filter { picked.contains($0.id) && !have.contains($0.id) }.map { Chosen(deviceId: $0.id, commands: SceneSetting.capture($0)) }
                }
            }
        }
        .sheet(item: $adjusting) { item in
            if let index = chosen.firstIndex(where: { $0.deviceId == item.id }), let device = device(item.id) {
                SceneDeviceSheet(device: device, commands: $chosen[index].commands) {
                    adjusting = nil
                    withAnimation(.smooth) { chosen.removeAll { $0.deviceId == item.id } }
                }
            }
        }
    }

    /// The scene's icon in its colour, which opens the icon and colour choices, beside its name.
    private var identity: some View {
        HStack(spacing: Space.s) {
            Button { choosingIcon = true } label: { IconStyleMark(symbol: TileIcons.symbol(icon), color: color, size: 36) }
                .buttonStyle(.plain)
                .accessibilityLabel("Icon and Colour")
                .accessibilityValue(color.capitalized)
                .accessibilityHint("Chooses the scene’s icon and colour")
                .accessibilityIdentifier("scene-icon")
            TextField("Scene name", text: $name)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .frame(maxHeight: .infinity)
                .accessibilityIdentifier("sceneName")
        }
        .frame(height: 56)
    }

    @ViewBuilder private var devicesSections: some View {
        let local = placed.contains { $0.device.isHomeKit }
        let notes = VStack(alignment: .leading, spacing: Space.xxs) {
            if guarded { Text("A scene can lock and close, but never unlock or open.") }
            if local { Text("Apple Home devices are set by this \(Self.here) when the scene runs in the Hearth app, not from the web or an automation.") }
            if unreachable > 0 { Text(unreachable == 1 ? "One Apple Home device in this scene isn’t on this \(Self.here). It stays in the scene." : "\(unreachable) Apple Home devices in this scene aren’t on this \(Self.here). They stay in the scene.") }
        }
        let add = AddRow(title: chosen.isEmpty ? "Add Devices" : "Add or Remove Devices") { picking = true }
            .disabled(candidates.isEmpty)
            .accessibilityIdentifier("scene-add-devices")
        if placed.isEmpty {
            Section { add } header: { Text("Devices") } footer: { notes }
        } else {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Space.xs)], spacing: Space.xs) {
                    ForEach(placed, id: \.device.id) { device, index in
                        SceneDeviceTile(device: device, commands: $chosen[index].commands) { adjusting = Adjusting(id: chosen[index].deviceId) }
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
        chosen = chosen.map { item in device(item.deviceId).map { Chosen(deviceId: item.deviceId, commands: SceneSetting.capture($0)) } ?? item }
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
        let actions = chosen.flatMap { item in
            let id = Device.isHomeKit(item.deviceId) && !item.deviceId.contains("?") ? store.homeKit?.link(item.deviceId) ?? item.deviceId : item.deviceId
            return item.commands.map { SceneAction(deviceId: id, command: $0) }
        }
        let input = SceneInput(name: name.trimmingCharacters(in: .whitespaces), icon: icon, color: color, actions: actions)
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

/// A device in a scene as the Home app shows it: its icon, name and how the scene sets it. Off it sits like a grouped
/// cell; on it takes a soft tint of the device's colour. A tap switches it on or off where it can be; a hold, or a tap on
/// one that cannot, opens the rest of its settings.
private struct SceneDeviceTile: View {
    let device: Device
    @Binding var commands: [DeviceCommand]
    let adjust: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let setting = SceneSetting(device: device, commands: commands)
        let active = setting.active
        let style = TileIcons.defaultStyle(device)
        let tint = Color.tile(style.color == "graphite" ? "blue" : style.color)
        let ink = scheme == .dark ? tint.mix(with: .white, by: 0.15) : tint.mix(with: .black, by: style.color == "amber" ? 0.4 : 0.2)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: Space.xxs) {
                Image(systemName: TileIcons.symbol(style.icon))
                    .font(.title3)
                    .symbolVariant(active ? .fill : .none)
                    .foregroundStyle(active ? ink : Color.secondary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(active ? tint.opacity(scheme == .dark ? 0.3 : 0.2) : Color(.tertiarySystemFill)))
                Spacer(minLength: 0)
                if device.isHomeKit {
                    HStack(spacing: 2) {
                        Image(systemName: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")
                        Text(SceneEditor.here)
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                }
            }
            Spacer(minLength: Space.xs)
            Text(device.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
            Text(caption(setting)).font(.footnote).foregroundStyle(active ? AnyShapeStyle(ink) : AnyShapeStyle(.secondary)).lineLimit(1).contentTransition(.numericText())
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            shape.fill(Color(.secondarySystemGroupedBackground))
                .overlay { if active { shape.fill(tint.opacity(scheme == .dark ? 0.18 : 0.13)) } }
                .overlay { if active { shape.strokeBorder(tint.opacity(scheme == .dark ? 0.32 : 0.35), lineWidth: 1) } }
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture(perform: tap)
        .onLongPressGesture(minimumDuration: 0.4) {
            Haptics.tap()
            adjust()
        }
        .animation(Motion.reduced(Motion.snappy), value: active)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(device.name)
        .accessibilityValue(device.isHomeKit ? "\(setting.words), set by this \(SceneEditor.here)" : setting.words)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, tap)
        .accessibilityAction(named: "More Settings", adjust)
        .accessibilityIdentifier("scene-tile-\(device.id)")
    }

    private func caption(_ setting: SceneSetting) -> String {
        device.available ? setting.words : "\(setting.words) · No Response"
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
                    if device.isHomeKit { Text("Set by this \(SceneEditor.here) when the scene runs in the Hearth app.") }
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

/// Every device a scene can set, by room in the home's order and searchable, ticked on and off together. Settings and
/// diagnostics entities sit at the end of their room, as on the web. Outside a search, devices that are not responding and
/// not ticked wait behind a toggle at the end.
private struct SceneDevicePicker: View {
    let devices: [Device]
    let rooms: [String]
    let done: (Set<String>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>
    @State private var query = ""
    @State private var source = DeviceSourceFilter.all
    @State private var identifier = DeviceIdentifier()
    @State private var showingSilent = false
    private let included: Set<String>

    init(devices: [Device], rooms: [String], included: Set<String>, done: @escaping (Set<String>) -> Void) {
        self.devices = devices
        self.rooms = rooms
        self.done = done
        _picked = State(initialValue: included)
        self.included = included
    }

    private var shown: [Device] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return devices.filter { device in
            source.admits(homeKit: device.isHomeKit) && (words.isEmpty || [device.name, device.room ?? "", KindInfo.label(device.kind)].contains { $0.localizedStandardContains(words) })
        }
    }

    var body: some View {
        let all = shown
        let silent = query.isEmpty ? all.filter { !$0.available && !included.contains($0.id) } : []
        let shown = silent.isEmpty ? all : all.filter { device in !silent.contains { $0.id == device.id } }
        let found = identifier.identified(shown)
        let grouped = Dictionary(grouping: shown.filter { !identifier.found.contains($0.id) }) { $0.room ?? "No Room" }
        let order = grouped.keys.sorted { (rooms.firstIndex(of: $0) ?? ($0 == "No Room" ? .max : .max - 1), $0) < (rooms.firstIndex(of: $1) ?? ($1 == "No Room" ? .max : .max - 1), $1) }
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: Space.s) {
                        if DeviceSourceFilter.applies(to: devices.map(\.isHomeKit)) { DeviceSourcePicker(selection: $source) }
                        IdentifyControls(identifier: identifier)
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                .listSectionMargins(.horizontal, 0)
                if !found.isEmpty {
                    Section("Identified") { ForEach(found) { row($0) } }
                }
                ForEach(order, id: \.self) { room in
                    Section(room) { ForEach(grouped[room, default: []].sorted { ($0.base.isAuxiliary == true ? 1 : 0, $0.name) < ($1.base.isAuxiliary == true ? 1 : 0, $1.name) }) { row($0) } }
                }
                if !silent.isEmpty {
                    Section {
                        NotRespondingToggle(count: silent.count, shown: $showingSilent)
                    }
                    .listRowBackground(Color.clear)
                    if showingSilent {
                        Section("Not Responding") { ForEach(silent.sorted { $0.name < $1.name }) { row($0) } }
                    }
                }
            }
            .identifying(identifier, among: devices)
            .overlay { if all.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, room or kind")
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

    private func detail(_ device: Device) -> String {
        let parts: [String?] = [device.isHomeKit ? "Apple Home, set by this \(SceneEditor.here)" : nil, device.available ? nil : "No Response", KindInfo.label(device.kind)]
        return parts.compactMap(\.self).joined(separator: " · ")
    }

    private func row(_ device: Device) -> some View {
        let on = picked.contains(device.id)
        let style = TileIcons.defaultStyle(device)
        return Button {
            Haptics.tick()
            if picked.remove(device.id) == nil { picked.insert(device.id) }
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: TileIcons.symbol(style.icon))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color(.tertiarySystemFill)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(device.name).foregroundStyle(.primary).lineLimit(1)
                    Text(detail(device)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                .opacity(device.available ? 1 : 0.6)
                Spacer(minLength: Space.xs)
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
        case .scene: return [.activate]
        case .mediaPlayer(let e): return e.can.pause ? [.media(e.playing && e.can.play ? .play : .pause)] : []
        case .vacuum(let e): return e.can.start && e.state == "cleaning" ? [.vacuum("start")] : e.can.dock ? [.vacuum("dock")] : []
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

    var plays: Bool { commands.contains(.media(.play)) }
    var cleans: Bool { commands.contains(.vacuum("start")) }

    /// The commands with the device switched the other way, for a device a scene can turn on and off.
    var toggled: [DeviceCommand]? {
        switch device {
        case .light, .fan: turned(!on)
        case .switch: turned(!commands.contains(.power(true)))
        case .mediaPlayer(let e) where e.can.play: [.media(plays ? .pause : .play)]
        case .vacuum(let e) where e.can.start && e.can.dock: [.vacuum(cleans ? "dock" : "start")]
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
        case .scene: true
        case .mediaPlayer: plays
        case .vacuum: cleans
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
        case .scene(let e): e.variant == "button" ? "Pressed" : "Runs"
        case .mediaPlayer: plays ? "Plays" : "Pauses"
        case .vacuum: cleans ? "Cleans" : "Docks"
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
        case .mediaPlayer(let e) where e.can.play:
            choice(["Play": [.media(.play)], "Pause": [.media(.pause)]], order: ["Play", "Pause"])
        case .vacuum(let e) where e.can.start && e.can.dock:
            choice(["Clean": [.vacuum("start")], "Dock": [.vacuum("dock")]], order: ["Clean", "Dock"])
        case .scene, .mediaPlayer, .vacuum:
            LabeledContent("In This Scene", value: setting.words)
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

    /// A segmented choice between a few fixed settings, as titles in `order`.
    private func choice(_ options: [String: [DeviceCommand]], order: [String]) -> some View {
        LabeledContent("In This Scene") {
            Picker("\(device.name) in this scene", selection: Binding(get: { options.first { $0.value == commands }?.key ?? order[0] }, set: { Haptics.tick(); commands = options[$0] ?? commands })) {
                ForEach(order, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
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
