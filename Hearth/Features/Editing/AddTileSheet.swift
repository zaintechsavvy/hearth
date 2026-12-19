import SwiftUI

/// The web's add gallery: what kind of tile, then for a device kind which device it shows. A widget is added at once,
/// and every new tile takes the first free spot.
struct AddTileSheet: View {
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var identifier = DeviceIdentifier()

    static let deviceKinds = Set(KindInfo.gallery[0].kinds)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    if !DeviceList.devices(nil, snapshot: snapshot).isEmpty { IdentifyControls(identifier: identifier) }
                    if query.isEmpty, !identifier.active {
                        ForEach(KindInfo.gallery, id: \.title) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(section.title).font(.headline).padding(.leading, Space.xxs).accessibilityAddTraits(.isHeader)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 10)], spacing: 10) {
                                    ForEach(section.kinds, id: \.self) { kind in card(kind) }
                                }
                            }
                        }
                        .transition(.opacity)
                    } else {
                        DeviceList(kind: nil, query: query, editor: editor, snapshot: snapshot, identifier: identifier) { add(kind: $0, link: $1) }
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, Space.l)
                .animation(Motion.fade, value: query.isEmpty && !identifier.active)
                .identifying(identifier, among: DeviceList.devices(nil, snapshot: snapshot))
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search devices and rooms")
            .navigationTitle("Add a tile")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { kind in
                DeviceChooser(kind: kind, editor: editor, snapshot: snapshot) { add(kind: kind, link: $0) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Templates") { editor.sheet = .templates } }
                ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } }
            }
        }
        .presentationSizing(.form)
        .presentationBackground(.thickMaterial)
    }

    @ViewBuilder private func card(_ kind: String) -> some View {
        let info = KindInfo.all[kind] ?? (label: KindInfo.label(kind), icon: "house", color: "graphite")
        let label = VStack(alignment: .leading, spacing: 10) {
            TilePreviewIcon(icon: info.icon, color: info.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(info.label).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.85)
                Text(note(kind)).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .contentShape(.rect(cornerRadius: 20))
        Group {
            if Self.deviceKinds.contains(kind) {
                NavigationLink(value: kind) { label }
            } else {
                Button { add(kind: kind, link: nil) } label: { label }
            }
        }
        .buttonStyle(PressStyle())
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: 20))
        .accessibilityIdentifier("kind-\(kind)")
    }

    private func note(_ kind: String) -> String {
        guard Self.deviceKinds.contains(kind) else { return KindInfo.notes[kind] ?? "" }
        let candidates = DeviceList.candidates(kind, snapshot: snapshot)
        let count = candidates.filter(\.available).count
        return candidates.isEmpty ? "None connected yet" : count == 0 ? "None responding" : count == 1 ? "1 available" : "\(count) available"
    }

    private func add(kind: String, link: String?) {
        Haptics.tap()
        let adjustable = snapshot.device(link)?.hasLevel ?? false
        withAnimation(Tiles.spring) { editor.add(.new(kind: kind, link: link, size: DashboardLayout.defaultSize(kind, adjustable: adjustable))) }
        dismiss()
    }
}

/// Which device a tile of `kind` shows: its candidates by room, searchable, with adding the tile unlinked when it is new.
struct DeviceChooser: View {
    let kind: String
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    var current: String?
    var adding = true
    let choose: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var source = DeviceSourceFilter.all
    @State private var identifier = DeviceIdentifier()

    var body: some View {
        let candidates = DeviceList.candidates(kind, snapshot: snapshot)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if candidates.isEmpty {
                    ContentUnavailableView("Nothing to link yet", systemImage: "link", description: Text("Connect Home Assistant or a Matter server in Settings, then come back\(adding ? ", or add the tile now and link it later" : "")."))
                } else {
                    if DeviceSourceFilter.applies(to: candidates.map { Device.isHomeKit($0.id) }) { DeviceSourcePicker(selection: $source) }
                    IdentifyControls(identifier: identifier)
                    DeviceList(kind: kind, query: query, editor: editor, snapshot: snapshot, current: current, identifier: identifier, source: source) { _, link in
                        choose(link)
                        if !adding { dismiss() }
                    }
                }
                if adding {
                    Button("Add without linking") { choose(nil) }
                        .buttonStyle(.glass)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .identifying(identifier, among: DeviceList.devices(kind, snapshot: snapshot))
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or room")
        .navigationTitle("Choose the \(KindInfo.label(kind).lowercased())")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Devices, cameras and scenes grouped by room on glass, for one kind of tile or, while searching, every kind.
struct DeviceList: View {
    struct Candidate: Identifiable {
        var id: String
        var kind: String
        var name: String
        var room: String?
        var detail: String
        var icon: String
        var color: String
        var available = true
    }

    let kind: String?
    let query: String
    let editor: DashboardEditor
    let snapshot: HomeSnapshot
    var current: String?
    var identifier: DeviceIdentifier?
    var source = DeviceSourceFilter.all
    let choose: (String, String) -> Void
    @State private var showingSilent = false

    /// The devices behind a kind's candidates, or behind every device kind's.
    static func devices(_ kind: String?, snapshot: HomeSnapshot) -> [Device] {
        let ids = Set((kind.map { [$0] } ?? KindInfo.gallery[0].kinds).flatMap { candidates($0, snapshot: snapshot).map(\.id) })
        return snapshot.devices.filter { ids.contains($0.id) }
    }

    /// Ports the web's `candidates`: what a tile of `kind` can show.
    static func candidates(_ kind: String, snapshot: HomeSnapshot) -> [Candidate] {
        var list: [Candidate] = []
        if kind == "scene" {
            list += snapshot.scenes.map { Candidate(id: "scene:\($0.id)", kind: kind, name: $0.name, detail: "\($0.actions.count) \($0.actions.count == 1 ? "action" : "actions")", icon: $0.icon ?? HearthScene.defaultIcon, color: $0.color ?? HearthScene.defaultColor) }
        }
        if kind == "camera" {
            list += snapshot.cameras.map { Candidate(id: "camera:\($0.id)", kind: kind, name: $0.name, detail: "RTSP camera", icon: "camera", color: "graphite") }
            list += HomeKitCameras.shared.cameras.map {
                Candidate(id: HomeKitCameras.link($0), kind: kind, name: $0.name, room: $0.room, detail: ["Apple Home", $0.home].compactMap(\.self).joined(separator: " · "), icon: "camera", color: "graphite", available: $0.reachable)
            }
        }
        let kinds = KindInfo.devices(for: kind)
        for device in snapshot.devices where kinds.contains(device.kind) {
            if case .binarySensor(let sensor) = device {
                if kind == "leak", sensor.sensorClass != "leak" { continue }
                if kind == "event", sensor.sensorClass != "other" || device.name.range(of: "bell|ding|chime|ring", options: [.regularExpression, .caseInsensitive]) == nil { continue }
            }
            let style = TileIcons.defaultStyle(device)
            list.append(Candidate(id: device.id, kind: kind, name: device.name, room: device.room, detail: [device.isHomeKit ? "Apple Home" : "", KindInfo.label(device.kind), device.state.text].filter { !$0.isEmpty }.joined(separator: " · "), icon: style.icon, color: style.color, available: device.available))
        }
        return list
    }

    /// While searching every kind, each device appears once, as the kind it is.
    private var matching: [Candidate] {
        let all = kind.map { Self.candidates($0, snapshot: snapshot) } ?? KindInfo.gallery[0].kinds.flatMap { kind in
            Self.candidates(kind, snapshot: snapshot).filter { snapshot.device($0.id).map { $0.kind == kind } ?? true }
        }
        return all.filter { candidate in
            source.admits(homeKit: Device.isHomeKit(candidate.id)) && (query.isEmpty || [candidate.name, candidate.room ?? "", candidate.detail].contains { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    /// Outside a search, devices that are not responding wait behind a toggle at the end, unless one is linked.
    var body: some View {
        let all = matching
        let silent = query.isEmpty ? all.filter { !$0.available && $0.id != current } : []
        let matching = silent.isEmpty ? all : all.filter { candidate in !silent.contains { $0.id == candidate.id } }
        let found = identifier?.identified(matching) ?? []
        let order = snapshot.rooms
        let spotify = matching.filter { item in isSpotify(item) && !found.contains { $0.id == item.id } }
        let grouped = Dictionary(grouping: matching.filter { item in !isSpotify(item) && !found.contains { $0.id == item.id } }) { $0.room ?? "No room" }.mapValues { $0.sorted { $0.name < $1.name } }
        let rooms = grouped.keys.sorted { (order.firstIndex(of: $0) ?? .max, $0) < (order.firstIndex(of: $1) ?? .max, $1) }
        if all.isEmpty {
            ContentUnavailableView.search(text: query)
        }
        if !found.isEmpty { group("Identified", found) }
        if !spotify.isEmpty { group("Spotify", spotify) }
        ForEach(rooms, id: \.self) { room in group(room, grouped[room, default: []]) }
        if !silent.isEmpty {
            NotRespondingToggle(count: silent.count, shown: $showingSilent)
            if showingSilent { group("Not responding", silent.sorted { $0.name < $1.name }).transition(.opacity) }
        }
    }

    private func isSpotify(_ candidate: Candidate) -> Bool {
        if case .mediaPlayer(let player) = snapshot.device(candidate.id) { return player.fields.platform == "spotify" }
        return false
    }

    private func group(_ title: String, _ items: [Candidate]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(items) { candidate in
                    row(candidate)
                    if candidate.id != items.last?.id { Divider().padding(.leading, 58) }
                }
            }
            .clipShape(.rect(cornerRadius: 20))
            .glassEffect(.regular, in: .rect(cornerRadius: 20))
        }
    }

    private func row(_ candidate: Candidate) -> some View {
        let placed = editor.tiles.contains { $0.link == candidate.id }
        return Button { choose(candidate.kind, candidate.id) } label: {
            HStack(spacing: 12) {
                Group {
                    if isSpotify(candidate) {
                        SpotifyMark().frame(width: 32, height: 32)
                    } else {
                        TilePreviewIcon(icon: candidate.icon, color: candidate.color)
                    }
                }
                .opacity(candidate.available ? 1 : 0.5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(candidate.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                    Text(candidate.available ? candidate.detail : "No response").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                .opacity(candidate.available ? 1 : 0.6)
                Spacer(minLength: 8)
                if candidate.id == current {
                    Text("Linked").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                } else if placed {
                    Text("On this page").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .identifiedHighlight(identifier?.isFlashing(candidate.id) == true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("add-\(candidate.id)")
    }
}

/// A tile's icon on a small square of its colour, the way the web lists what can be added.
struct TilePreviewIcon: View {
    let icon: String
    let color: String

    var body: some View {
        let tint = color == "graphite" ? Color.primary.opacity(0.7) : Color.tile(color)
        Image(systemName: TileIcons.symbol(icon))
            .font(.system(size: 15))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(0.14)))
    }
}
