import SwiftUI

/// The web's Customize: the tile as it will look, what it shows, its name, icon and size, the rest under Advanced, and
/// taking it off the page. Every change shows at once and saves itself. A template's placeholder opens on its devices.
struct TileSettingsSheet: View {
    let tileId: String
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    /// Whether the dashboard behind is a phone's: a form sheet is compact even on an iPad, so it cannot tell for itself.
    let phone: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingRemove = false
    @State private var name = ""
    @State private var creatingScene = false
    @State private var choosing: Bool
    @State private var advanced = false
    @State private var inActivity = true
    @Environment(\.dynamicTypeSize) private var dynamicType

    private static let row = RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.05))
    private static let colors = ["amber", "orange", "rose", "violet", "blue", "teal", "green", "graphite"]
    private static let shownAs = [("Light", "light", "lightbulb"), ("Switch", "switch", "power"), ("Fan", "fan", "fan"), ("Outlet", "switch", "plug")]

    init(tileId: String, editor: DashboardEditor, snapshot: HomeSnapshot, phone: Bool) {
        self.tileId = tileId
        self.editor = editor
        self.snapshot = snapshot
        self.phone = phone
        let tile = editor.tile(tileId)
        _choosing = State(initialValue: tile?.slot != nil)
        _name = State(initialValue: snapshot.device(tile?.link).map { $0.isHomeKit ? tile?.label ?? $0.name : $0.name } ?? "")
    }

    var body: some View {
        NavigationStack {
            if let tile = editor.tile(tileId) {
                let device = snapshot.device(tile.link)
                let title = tile.label ?? device?.name ?? tile.slot.map(SlotTile.title) ?? PlaceholderTile.title(tile.kind)
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        preview(tile)
                        if tile.slot != nil || AddTileSheet.deviceKinds.contains(tile.kind) { section("Device") { deviceRow(tile) } }
                        if let device {
                            nameAndRoom(tile, device: device)
                            section("Icon") { icon(tile, device: device) }
                        }
                        if let options = DashboardLayout.sizeOptions[tile.kind], options.count > 1 {
                            section("Size") { TemplatePicker(tile: tile, options: options, phone: phone) { option in editor.resize(tileId, to: option, phone: phone) }.equatable() }
                        }
                        more(tile, device: device)
                        remove(title)
                    }
                    .padding(20)
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(isPresented: $choosing) {
                    DeviceChooser(kind: tile.slot ?? tile.kind, editor: editor, snapshot: snapshot, current: tile.link, adding: false) { link in
                        if let link {
                            withAnimation(Tiles.spring) { editor.relink(tileId, to: link, kind: tile.slot == nil ? nil : snapshot.device(link)?.kind) }
                            name = snapshot.device(link)?.name ?? ""
                        }
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                            .buttonStyle(.glassProminent)
                            .tint(.primary)
                            .foregroundStyle(Color(uiColor: .systemBackground))
                            .accessibilityIdentifier("settings-done")
                    }
                }
                .task(id: device?.id) { inActivity = !editor.store.muted.contains { $0.id == device?.id } }
                .onDisappear { if let device { editor.rename(tileId, device: device, to: name) } }
            }
        }
        .presentationDetents([.large])
        .presentationSizing(.form)
        .presentationBackground(.thickMaterial)
        .accessibilityIdentifier("tile-settings")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4)
            content()
        }
    }

    /// The tile drawn at its size, as the web's preview, leaving out tiles that stream or play. On a phone, the tile as
    /// the phone's arrangement draws it.
    @ViewBuilder private func preview(_ tile: Tile) -> some View {
        if !["camera", "media_player"].contains(tile.kind) {
            let unit: CGFloat = phone ? 80 : 112, gap: CGFloat = phone ? 10 : 14, row = unit * (phone ? 1.22 : 1)
            let drawn = phone ? PhoneLayout.drawn(tile) : tile, span = phone ? PhoneLayout.span(drawn) : tile.size, columns = min(span.columns, 4)
            TileView(tile: named(drawn), snapshot: snapshot)
                .equatable()
                .environment(\.tilePreview, true)
                .frame(width: CGFloat(columns) * unit + CGFloat(columns - 1) * gap, height: CGFloat(span.rows) * row + CGFloat(span.rows - 1) * gap)
                .allowsHitTesting(false)
                .environment(editor.store)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.primary.opacity(0.04)))
                .animation(Tiles.spring, value: tile)
                .accessibilityHidden(true)
        }
    }

    private func rowLabel<Leading: View>(_ trailing: String? = nil, @ViewBuilder leading: () -> Leading) -> some View {
        HStack(spacing: 12) {
            leading()
            Spacer()
            if let trailing { Text(trailing).foregroundStyle(.secondary).lineLimit(1) }
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .contentShape(.rect)
        .background(Self.row)
    }

    /// A linked device shows only where it comes from, since its name is in the field below; anything else shows its name.
    private func link(_ tile: Tile) -> some View {
        let unlinked = tile.link == nil || tile.slot != nil
        let device = unlinked ? nil : snapshot.device(tile.link)
        return Button { choosing = true } label: {
            if let device {
                rowLabel(device.isHomeKit ? "Apple Home" : source(of: device)) { Text("Change device").font(.body.weight(.medium)) }
            } else {
                rowLabel(unlinked ? "Choose" : "Change") {
                    Text(linkedName(tile) ?? "None").font(.body.weight(.medium)).foregroundStyle(unlinked ? .secondary : .primary).lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tile-device")
    }

    /// The device row, with the device a connection has for an Apple Home accessory beneath it.
    private func deviceRow(_ tile: Tile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            link(tile)
            if let twin = twin(of: tile) {
                Text("Also in \(source(of: twin)) as \(twin.base.sourceName ?? twin.name)").font(.footnote).foregroundStyle(.secondary).padding(.leading, 4)
            }
        }
    }

    private func source(of device: Device) -> String {
        snapshot.integrations.first { $0.id == device.base.integrationId }?.name ?? "its app"
    }

    /// The device a connection has for an Apple Home tile's accessory: the one named by the tile's `twin` option, else the one the server found.
    private func twin(of tile: Tile) -> Device? {
        guard snapshot.device(tile.link)?.isHomeKit == true, let id = tile.options.text("twin") ?? snapshot.twins?[tileId], !id.isEmpty else { return nil }
        return snapshot.device(id)
    }

    /// The tile as it will look once the name being typed is saved, which happens on Done.
    private func named(_ tile: Tile) -> Tile {
        guard let device = snapshot.device(tile.link) else { return tile }
        var tile = tile
        let typed = name.trimmingCharacters(in: .whitespaces)
        tile.label = typed.isEmpty ? device.base.sourceName ?? device.name : typed
        return tile
    }

    /// The name a device has in its integration, or in Apple Home, when Hearth calls it something else.
    private func original(of device: Device, on tile: Tile) -> String? {
        if device.isHomeKit { return tile.label.flatMap { $0 == device.name ? nil : device.name } }
        return device.base.sourceName
    }

    /// The name and room side by side, their notes beneath both. The name renames the device everywhere in Hearth,
    /// Activity included, not this tile alone; an Apple Home device's name is its tile's, which the server also gives the
    /// device Home Assistant has for the same accessory. Its room is its tile's too, with Apple Home's own left as it is.
    private func nameAndRoom(_ tile: Tile, device: Device) -> some View {
        let original = original(of: device, on: tile)
        let appleHome = device.isHomeKit ? editor.appleHomeRoom(device) : nil
        let room = device.isHomeKit ? tile.options.text("room") ?? appleHome : device.room
        let notes = [
            original.map { "Clear the name to use \($0) again." },
            device.isHomeKit ? appleHome.map { room == $0 ? "Room as in Apple Home." : "\($0) in Apple Home, which stays as it is." } ?? "Room only in Hearth. Apple Home stays as it is." : nil,
        ].compactMap(\.self)
        let layout = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 26)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return VStack(alignment: .leading, spacing: 8) {
            layout {
                section("Name") {
                    TextField(original ?? device.name, text: $name)
                        .submitLabel(.done)
                        .onSubmit { editor.rename(tileId, device: device, to: name) }
                        .accessibilityLabel("Name")
                        .padding(.horizontal, 16)
                        .frame(minHeight: 50)
                        .background(Self.row)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                section("Room") {
                    NavigationLink {
                        RoomChooser(current: room, rooms: snapshot.rooms, appleHome: device.isHomeKit ? .some(appleHome) : nil) { picked in
                            Haptics.tick()
                            withAnimation(Tiles.spring) { editor.place(tileId, device: device, in: picked) }
                        }
                    } label: {
                        rowLabel { Text(room ?? "No room").font(.body.weight(.medium)).foregroundStyle(room == nil ? .secondary : .primary).lineLimit(1) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Room")
                    .accessibilityValue(room ?? "No room")
                    .accessibilityIdentifier("tile-room")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(notes, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary).padding(.leading, 4) }
        }
    }

    private func icon(_ tile: Tile, device: Device) -> some View {
        let current = tile.icon ?? TileIcons.defaultStyle(device).icon
        return NavigationLink {
            IconChooser(current: current) { icon in editor.style(tileId, icon: icon) }
        } label: {
            rowLabel {
                Image(systemName: TileIcons.symbol(current)).font(.system(size: 17)).frame(width: 24)
                Text(current.replacingOccurrences(of: "-", with: " ").capitalized).font(.body.weight(.medium))
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tile-icon")
    }

    private func more(_ tile: Tile, device: Device?) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            Button {
                Haptics.tick()
                withAnimation(.smooth) { advanced.toggle() }
            } label: {
                HStack {
                    Text("Advanced").font(.body.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).rotationEffect(.degrees(advanced ? 90 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .contentShape(.rect)
                .background(Self.row)
            }
            .buttonStyle(.plain)
            .accessibilityValue(advanced ? "Shown" : "Hidden")
            .accessibilityIdentifier("tile-advanced")
            if advanced {
                if let device, ["light", "switch", "fan"].contains(device.kind) { section("Show as") { showAs(tile, device: device) } }
                if let device { section("Colour") { colors(tile.color ?? TileIcons.defaultStyle(device).color) } }
                if tile.kind == "camera" { section("Video") { video(tile) } }
                if device != nil { section("On this tile") { toggles(tile) } }
                if let device { section("Activity") { activity(tile, device: device) } }
                section("Show when") { showWhen(tile) }
                if tile.kind == "scene" {
                    Button("New scene", systemImage: "plus") { creatingScene = true }
                        .buttonStyle(.glass)
                        .accessibilityIdentifier("create-scene")
                        .sheet(isPresented: $creatingScene) {
                            SceneEditor(scene: nil) { id in withAnimation(Tiles.spring) { editor.relink(tileId, to: "scene:\(id)") } }.environment(editor.store)
                        }
                }
            }
        }
    }

    /// What an on/off device shows as everywhere in Hearth. A switch wearing the plug reads as an outlet, and a pick
    /// brings its kind's icon unless the tile wears one chosen by hand.
    private func showAs(_ tile: Tile, device: Device) -> some View {
        let icon = tile.icon ?? TileIcons.defaultStyle(device).icon
        let current = device.kind == "switch" ? (icon == "plug" ? "Outlet" : "Switch") : Self.shownAs.first { $0.1 == device.kind }?.0 ?? ""
        return Picker("Show as", selection: Binding(get: { current }, set: { label in
            guard let choice = Self.shownAs.first(where: { $0.0 == label }) else { return }
            Haptics.tick()
            let own = tile.icon.map { icon in !Self.shownAs.contains { $0.2 == icon } } ?? false
            withAnimation(Tiles.spring) { editor.show(tileId, as: choice.1, icon: own ? nil : choice.2) }
            guard choice.1 != device.kind else { return }
            let store = editor.store
            Task { try? await store.showAs(device.id, choice.1 == device.base.sourceKind ? nil : choice.1) }
        })) {
            ForEach(Self.shownAs, id: \.0) { Text($0.0).tag($0.0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("show-as")
    }

    private func showWhen(_ tile: Tile) -> some View {
        NavigationLink {
            ShowWhenPicker(tileId: tileId, editor: editor, snapshot: snapshot)
        } label: {
            rowLabel {
                Text(ShowWhenPicker.summary(tile.when, in: snapshot)).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("show-when")
    }

    private func linkedName(_ tile: Tile) -> String? {
        guard let link = tile.link, tile.slot == nil else { return nil }
        if link.hasPrefix("scene:") { return snapshot.scenes.first { "scene:\($0.id)" == link }?.name }
        if link.hasPrefix("camera:") { return snapshot.cameras.first { "camera:\($0.id)" == link }?.name }
        if HomeKitCameras.id(link) != nil, snapshot.device(link) == nil { return HomeKitCameras.shared.camera(link: link, label: tile.label)?.name ?? HomeKitCameras.name(link) ?? "Apple Home camera" }
        return snapshot.device(link)?.name ?? HomeKitDevices.name(link)
    }

    private func colors(_ current: String) -> some View {
        HStack(spacing: 10) {
            ForEach(Self.colors, id: \.self) { color in
                Button { withAnimation(Tiles.fade) { editor.style(tileId, color: color) } } label: {
                    Circle()
                        .fill(Color.tile(color))
                        .frame(width: 30, height: 30)
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(color == current ? 1 : 0), lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(color.capitalized)
                .accessibilityAddTraits(color == current ? .isSelected : [])
            }
        }
    }

    private func video(_ tile: Tile) -> some View {
        let snapshots = tile.options.text("video") == "snapshots"
        return VStack(alignment: .leading, spacing: 10) {
            Picker("Video", selection: Binding(get: { snapshots }, set: { editor.setValue(tileId, "video", $0 ? .string("snapshots") : nil) })) {
                Text("Live").tag(false)
                Text("Snapshots").tag(true)
            }
            .pickerStyle(.segmented)
            if snapshots {
                LabeledContent("New picture") {
                    Picker("New picture", selection: Binding(get: { tile.options.number("every") }, set: { editor.setValue(tileId, "every", $0.map(JSONValue.number)) })) {
                        Text("When the screen wakes").tag(Double?.none)
                        Text("Every 10 s").tag(Double?.some(10))
                        Text("Every 30 s").tag(Double?.some(30))
                        Text("Every minute").tag(Double?.some(60))
                        Text("Every 5 min").tag(Double?.some(300))
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(Self.row)
            }
        }
    }

    private func toggles(_ tile: Tile) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle("Room", isOn: binding(tile, "hideRoom", inverted: true)).padding(.vertical, 10)
            Divider()
            Toggle("Status", isOn: binding(tile, "hideStatus", inverted: true)).padding(.vertical, 10)
            if ["light", "switch", "fan", "lock", "cover", "binary_sensor", "event", "scene"].contains(tile.kind), (phone ? PhoneLayout.size(tile) : tile.size) != TileSize(1, 2) {
                Divider()
                Toggle("Glow when on", isOn: binding(tile, "glow", inverted: false)).padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 16)
        .background(Self.row)
    }

    /// Keeps the device's changes out of Activity, the Activity tile and widget for everyone at home, as muting does. An
    /// Apple Home tile keeps itself out, which also hides its twin's lines; showing it again unmutes the twin too.
    private func activity(_ tile: Tile, device: Device) -> some View {
        let twin = device.isHomeKit ? twin(of: tile) : nil
        let store = editor.store
        return VStack(alignment: .leading, spacing: 8) {
            Toggle("Show in Activity", isOn: Binding(get: {
                device.isHomeKit ? !tile.options.flag("quiet") && !store.muted.contains { $0.id == twin?.id } : inActivity
            }, set: { on in
                Haptics.tick()
                if device.isHomeKit {
                    editor.setOption(tileId, "quiet", !on)
                    if on, let twin, store.muted.contains(where: { $0.id == twin.id }) { Task { try? await store.setQuiet([twin.id], false) } }
                    return
                }
                inActivity = on
                Task {
                    do { try await store.setQuiet([device.id], !on) } catch {
                        Haptics.error()
                        inActivity = !on
                    }
                }
            }))
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(Self.row)
            .accessibilityIdentifier("show-in-activity")
            Text("For everyone at home. Alerts still come.").font(.footnote).foregroundStyle(.secondary).padding(.leading, 4)
        }
    }

    private func remove(_ title: String) -> some View {
        Button(confirmingRemove ? "Remove \(title)?" : "Remove tile", role: .destructive) {
            guard confirmingRemove else { return withAnimation(Tiles.fade) { confirmingRemove = true } }
            withAnimation(Tiles.spring) { editor.remove(tileId) }
            dismiss()
        }
        .frame(maxWidth: .infinity)
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityIdentifier("remove-tile")
    }

    private func binding(_ tile: Tile, _ key: String, inverted: Bool) -> Binding<Bool> {
        Binding {
            tile.options.flag(key) != inverted
        } set: { on in
            editor.setOption(tileId, key, on != inverted)
        }
    }
}

/// The templates a tile can take, each as its footprint and what it gives; drawn again only when the tile or the screen changes.
struct TemplatePicker: View, Equatable {
    let tile: Tile
    let options: [SizeOption]
    let phone: Bool
    let pick: (SizeOption) -> Void

    static func == (a: TemplatePicker, b: TemplatePicker) -> Bool { a.tile == b.tile && a.options == b.options && a.phone == b.phone }

    var body: some View {
        let rows = stride(from: 0, to: options.count, by: 2).map { Array(options[$0..<min($0 + 2, options.count)]) }
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(rows, id: \.self) { row in
                GridRow {
                    ForEach(row, id: \.self, content: card)
                    if row.count == 1 { Color.clear.gridCellUnsizedAxes(.vertical) }
                }
            }
        }
    }

    /// The name on one line, then the footprint and what it gives, so every card in a row is as tall as the tallest.
    private func card(_ option: SizeOption) -> some View {
        let selected = phone ? PhoneLayout.template(tile) == PhoneTemplate(size: option.size, variant: option.variant)
            : option.size == tile.size && option.variant == tile.options.text("variant")
        let span = phone ? PhoneLayout.span(PhoneLayout.drawn(picked(option))) : option.size
        let wide = span.columns > option.size.columns ? "Full width" : nil
        let note = SizeNotes.note(tile.kind, option.size)
        return Button {
            Haptics.tick()
            withAnimation(Tiles.spring) { pick(option) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                SizePreview(size: span, selected: selected, unit: 7)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(["\(option.size.columns)×\(option.size.rows)", note].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if let wide {
                        Label(wide, systemImage: "iphone").font(.caption.weight(.medium)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.primary)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(selected ? 0.07 : 0.03)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(selected ? 1 : 0.08), lineWidth: selected ? 2 : 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel([option.label, note, wide].compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func picked(_ option: SizeOption) -> Tile {
        var tile = tile
        tile.phone = PhoneTemplate(size: option.size, variant: option.variant)
        return tile
    }
}

/// The home's rooms on their own page, as Settings › Rooms lists them, with a new one added and picked at once. An
/// Apple Home device (`appleHome` set, to the room Apple Home keeps it in) can go back to that room instead of to none.
private struct RoomChooser: View {
    let current: String?
    let rooms: [String]
    let appleHome: String??
    let pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var name = ""

    var body: some View {
        Form {
            Section {
                if let appleHome {
                    option(appleHome ?? "", title: "As in Apple Home", detail: appleHome ?? "No room", selected: current == appleHome)
                } else {
                    option("", title: "No room", selected: current == nil)
                }
            }
            Section {
                ForEach(rooms, id: \.self) { option($0, title: $0, selected: current == $0 && current != appleHome) }
                AddRow(title: "New Room") { name = ""; adding = true }
                    .accessibilityIdentifier("new-room")
            } footer: {
                Text("Rooms are Hearth's, the same everywhere you sign in. Manage them in Settings › Rooms.")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Room")
        .navigationBarTitleDisplayMode(.inline)
        .alert("New Room", isPresented: $adding) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Add") {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return }
                pick(rooms.first { $0.localizedCaseInsensitiveCompare(trimmed) == .orderedSame } ?? String(trimmed.prefix(40)))
                dismiss()
            }
        } message: {
            Text("The device moves to it.")
        }
    }

    private func option(_ value: String, title: String, detail: String? = nil, selected: Bool) -> some View {
        Button {
            pick(value)
            dismiss()
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if let detail { Text(detail).foregroundStyle(.secondary) }
                Image(systemName: "checkmark").font(.body.weight(.semibold)).opacity(selected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The icon grid on its own page: the current icon, then every icon by what it is for, searchable. Goes back once one is picked.
private struct IconChooser: View {
    let current: String
    let pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        ScrollView {
            IconPicker(current: current, query: query) { icon in
                pick(icon)
                dismiss()
            }
            .equatable()
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search icons")
        .navigationTitle("Icon")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Every icon a tile can wear, by group, drawn again only when the chosen one or the search changes.
struct IconPicker: View, Equatable {
    let current: String
    var query = ""
    let pick: (String) -> Void

    static func == (a: IconPicker, b: IconPicker) -> Bool { a.current == b.current && a.query == b.query }

    var body: some View {
        let groups = TileIcons.groups(matching: query)
        VStack(alignment: .leading, spacing: 22) {
            if query.isEmpty {
                HStack(spacing: 14) {
                    Image(systemName: TileIcons.symbol(current))
                        .font(.system(size: 22, weight: .medium))
                        .frame(width: 56, height: 56)
                        .foregroundStyle(Color(uiColor: .systemBackground))
                        .background(Circle().fill(Color.primary))
                        .contentTransition(.symbolEffect(.replace))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current").font(.footnote).foregroundStyle(.secondary)
                        Text(TileIcons.label(current)).font(.body.weight(.medium))
                    }
                }
                .padding(.top, 8)
                .accessibilityElement(children: .combine)
            } else if groups.isEmpty {
                ContentUnavailableView.search(text: query).padding(.top, 40)
            }
            ForEach(groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group.title).font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                        ForEach(group.icons, id: \.self) { option($0) }
                    }
                }
            }
        }
    }

    private func option(_ icon: String) -> some View {
        Button { withAnimation(Tiles.fade) { pick(icon) } } label: {
            Image(systemName: TileIcons.symbol(icon))
                .font(.system(size: 17))
                .frame(width: 44, height: 44)
                .foregroundStyle(icon == current ? Color(uiColor: .systemBackground) : .primary)
                .background(Circle().fill(icon == current ? Color.primary : Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TileIcons.label(icon))
        .accessibilityAddTraits(icon == current ? .isSelected : [])
        .accessibilityIdentifier("icon-\(icon)")
    }
}

/// Ports `sizeNote`: what each template gives this kind of tile.
enum SizeNotes {
    private static let general: [String: String] = [
        "1x1": "Tap to switch", "2x1": "Name and status", "1x2": "Vertical slider", "2x2": "Details and slider", "2x3": "A longer list",
        "2x4": "Full height", "3x3": "Room for every control", "4x2": "Panoramic", "4x3": "Big picture", "4x4": "The biggest square",
    ]
    private static let camera = ["2x2": "A glance", "3x3": "A closer look", "4x2": "Panoramic", "4x3": "Big picture", "4x4": "The biggest square"]
    private static let thermostat = ["2x2": "Arrows beside the reading", "3x3": "A dial to drag", "4x2": "Arrows, modes along the bottom", "4x3": "A dial beside the room"]

    static func note(_ kind: String, _ size: TileSize) -> String {
        let key = size.description
        if key == "1x1" {
            return kind == "lock" ? "Tap to lock or unlock" : kind == "cover" ? "Tap to open or close" : kind == "scene" ? "Tap to run" : ["sensor", "binary_sensor", "event"].contains(kind) ? "Just the reading" : general[key] ?? ""
        }
        if key == "1x2", kind != "light", kind != "fan" { return kind == "lock" || kind == "cover" ? "One big button" : "A tall card" }
        if key == "2x2", kind == "lock" || kind == "cover" { return "State, name, and a button" }
        return (kind == "camera" ? camera[key] : kind == "thermostat" ? thermostat[key] : general[key]) ?? ""
    }
}

/// A tile's footprint drawn small on a four by four grid, so a size reads at a glance.
struct SizePreview: View {
    let size: TileSize
    var selected = false
    var unit: CGFloat = 15

    var body: some View {
        let gap: CGFloat = 2, side = 4 * unit + 3 * gap
        let columns = CGFloat(min(size.columns, 4)), rows = CGFloat(min(size.rows, 4))
        Canvas { context, _ in
            for row in 0..<4 {
                for column in 0..<4 {
                    let cell = CGRect(x: CGFloat(column) * (unit + gap), y: CGFloat(row) * (unit + gap), width: unit, height: unit)
                    context.fill(Path(roundedRect: cell, cornerRadius: 2), with: .color(.primary.opacity(0.07)))
                }
            }
            let height = rows * unit + (rows - 1) * gap
            let footprint = CGRect(x: 0, y: side - height, width: columns * unit + (columns - 1) * gap, height: height)
            context.fill(Path(roundedRect: footprint, cornerRadius: 3, style: .continuous), with: .color(.primary.opacity(selected ? 0.85 : 0.35)))
        }
        .frame(width: side, height: side)
    }
}
