import SwiftUI

/// The web's Customize: the tile as it will look, what it shows, its template, icon and colour, its own options, and
/// taking it off the page. Every change shows at once and saves itself.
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

    private static let row = RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.05))
    private static let colors = ["amber", "orange", "rose", "violet", "blue", "teal", "green", "graphite"]

    var body: some View {
        NavigationStack {
            if let tile = editor.tile(tileId) {
                let device = snapshot.device(tile.link)
                let title = tile.label ?? device?.name ?? PlaceholderTile.title(tile.kind)
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        preview(tile)
                        if AddTileSheet.deviceKinds.contains(tile.kind) { shows(tile) }
                        if let options = DashboardLayout.sizeOptions[tile.kind], options.count > 1 { section(phone ? "Template on iPhone" : "Template") {
                                TemplatePicker(tile: tile, options: options, phone: phone) { option in editor.resize(tileId, to: option, phone: phone) }.equatable()
                            } }
                        if let device {
                            let style = TileIcons.defaultStyle(device)
                            section("Icon") { IconPicker(current: tile.icon ?? style.icon) { icon in editor.style(tileId, icon: icon) }.equatable() }
                            section("Colour") { colors(tile.color ?? style.color) }
                        }
                        if tile.kind == "camera" { section("Video") { video(tile) } }
                        if let device { section("On this tile") { onTile(tile, device: device) } }
                        section("Show When") { showWhen(tile) }
                        remove(title)
                    }
                    .padding(20)
                }
                .navigationTitle("Customize \(title)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                            .buttonStyle(.glassProminent)
                            .tint(.primary)
                            .foregroundStyle(Color(uiColor: .systemBackground))
                            .accessibilityIdentifier("settings-done")
                    }
                }
                .onAppear { name = tile.label ?? "" }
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
            TileView(tile: drawn, snapshot: snapshot)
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

    private func shows(_ tile: Tile) -> some View {
        section("Shows") {
            NavigationLink {
                DeviceChooser(kind: tile.kind, editor: editor, snapshot: snapshot, current: tile.link, adding: false) { link in
                    if let link { withAnimation(Tiles.spring) { editor.relink(tileId, to: link) } }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "link").foregroundStyle(.secondary)
                    Text(linkedName(tile) ?? "Not linked yet").font(.body.weight(.medium)).foregroundStyle(.primary)
                    Spacer()
                    Text(tile.link == nil ? "Link" : "Change").foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .background(Self.row)
            if tile.kind == "scene" {
                Button("Create new scene", systemImage: "plus") { creatingScene = true }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("create-scene")
                    .sheet(isPresented: $creatingScene) {
                        SceneEditor(scene: nil) { id in withAnimation(Tiles.spring) { editor.relink(tileId, to: "scene:\(id)") } }.environment(editor.store)
                    }
            }
        }
    }

    private func showWhen(_ tile: Tile) -> some View {
        NavigationLink {
            ShowWhenPicker(tileId: tileId, editor: editor, snapshot: snapshot)
        } label: {
            HStack(spacing: 12) {
                Text(ShowWhenPicker.summary(tile.when, in: snapshot)).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Self.row)
        .accessibilityIdentifier("show-when")
    }

    private func linkedName(_ tile: Tile) -> String? {
        guard let link = tile.link else { return nil }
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
            Text(snapshots ? "A fresh picture when the screen wakes or every so often, for a screen that stays on. It plays live for two minutes when it comes on screen or is tapped." : "Streams the whole time it is on screen.")
                .font(.footnote).foregroundStyle(.secondary)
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
                }
            }
        }
    }

    private func onTile(_ tile: Tile, device: Device) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                TextField(device.name, text: $name)
                    .submitLabel(.done)
                    .onChange(of: name) { _, value in editor.style(tileId, label: value) }
                    .accessibilityLabel("Name on this tile")
                Text("Only this tile. Leave it empty to use the device's name.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 12)
            Divider()
            Toggle("Show the room", isOn: binding(tile, "hideRoom", inverted: true)).padding(.vertical, 10)
            Divider()
            Toggle("Show the status", isOn: binding(tile, "hideStatus", inverted: true)).padding(.vertical, 10)
            if ["light", "switch", "fan", "lock", "cover", "binary_sensor", "event", "scene"].contains(tile.kind), (phone ? PhoneLayout.size(tile) : tile.size) != TileSize(1, 2) {
                Divider()
                Toggle("Glow in its colour when on", isOn: binding(tile, "glow", inverted: false)).padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 16)
        .background(Self.row)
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
        LazyVGrid(columns: [GridItem(.adaptive(minimum: phone ? 150 : 220), spacing: 10)], spacing: 10) {
            ForEach(options, id: \.self) { option in
                let selected = phone ? PhoneLayout.template(tile) == PhoneTemplate(size: option.size, variant: option.variant)
                    : option.size == tile.size && option.variant == tile.options.text("variant")
                let span = phone ? PhoneLayout.span(PhoneLayout.drawn(picked(option))) : option.size
                let wide = span.columns > option.size.columns ? "Full width" : nil
                let note = SizeNotes.note(tile.kind, option.size)
                Button {
                    Haptics.tick()
                    withAnimation(Tiles.spring) { pick(option) }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        SizePreview(size: span, selected: selected, unit: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(option.label).font(.subheadline.weight(.medium))
                                Text("\(option.size.columns)×\(option.size.rows)").font(.caption).foregroundStyle(.secondary)
                            }
                            Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            if let wide {
                                Label(wide, systemImage: "iphone").font(.caption.weight(.medium)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.primary)
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(selected ? 0.07 : 0.03)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(selected ? 1 : 0.08), lineWidth: selected ? 2 : 1))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel([option.label, note, wide].compactMap(\.self).joined(separator: ", "))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func picked(_ option: SizeOption) -> Tile {
        var tile = tile
        tile.phone = PhoneTemplate(size: option.size, variant: option.variant)
        return tile
    }
}

/// Every icon a tile can wear, drawn again only when the chosen one changes.
struct IconPicker: View, Equatable {
    let current: String
    let pick: (String) -> Void

    static func == (a: IconPicker, b: IconPicker) -> Bool { a.current == b.current }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
            ForEach(TileIcons.names, id: \.self) { icon in
                Button { withAnimation(Tiles.fade) { pick(icon) } } label: {
                    Image(systemName: TileIcons.symbol(icon))
                        .font(.system(size: 17))
                        .frame(width: 44, height: 44)
                        .foregroundStyle(icon == current ? Color(uiColor: .systemBackground) : .primary)
                        .background(Circle().fill(icon == current ? Color.primary : Color.primary.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(icon.replacingOccurrences(of: "-", with: " "))
                .accessibilityAddTraits(icon == current ? .isSelected : [])
            }
        }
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
