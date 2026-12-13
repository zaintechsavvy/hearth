import SwiftUI

/// A robot vacuum. The large card rings a start button with the battery and lays the main actions under it; the small one opens them all in a sheet.
struct VacuumTile: View {
    let tile: Tile
    let vacuum: Entity<Vacuum>
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var error: String?
    @State private var width: CGFloat = 300

    private var cleaning: Bool { vacuum.state == "cleaning" }
    private var small: Bool { width < 240 }
    private var tone: TileTone { cleaning ? .on : .rest }
    private var tint: Color { .tile("teal") }

    var body: some View {
        content
            .foregroundStyle(tone.primary)
            .padding(tile.size.rows >= 2 ? 16 : 0)
            .padding(.horizontal, tile.size.rows >= 2 ? 0 : 14)
            .tileSurface(tone)
            .opacity(vacuum.available ? 1 : 0.55)
            .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
            .accessibilityElement(children: tile.size.rows >= 2 ? .contain : .ignore)
            .accessibilityLabel("\(vacuum.name), \(Device.vacuum(vacuum).state.text)")
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                TileBadge(symbol: "robotic.vacuum", tone: tone, tint: tint)
                    .symbolVariant(cleaning ? .fill : .none)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tile.label ?? vacuum.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(error ?? Device.vacuum(vacuum).state.text).font(.caption).foregroundStyle(error == nil ? (vacuum.state == "error" ? Color.red : tone.secondary) : .red).lineLimit(1)
                }
                Spacer(minLength: 0)
                if tile.size.rows == 1 {
                    Image(systemName: "ellipsis").font(.subheadline.weight(.medium)).frame(width: 32, height: 32).background(Circle().fill(Color.primary.opacity(0.08)))
                }
            }
            if tile.size.rows >= 2 {
                Spacer(minLength: 6)
                if cleaning ? vacuum.can.pause : vacuum.can.start {
                    VacuumGo(vacuum: vacuum, size: small ? 60 : 84) { send(.vacuum(cleaning ? "pause" : "start")) }.frame(maxWidth: .infinity)
                }
                Spacer(minLength: 6)
                HStack(spacing: small ? 4 : 8) {
                    if vacuum.can.dock { RoundAction(label: "Dock", symbol: "house", disabled: vacuum.state == "docked", size: small ? 32 : 40) { send(.vacuum("dock")) } }
                    if vacuum.can.locate { RoundAction(label: "Find", symbol: "location", size: small ? 32 : 40) { send(.vacuum("locate")) } }
                    if vacuum.can.spot { RoundAction(label: "Spot", symbol: "sparkles", size: small ? 32 : 40) { send(.vacuum("spot")) } }
                    if vacuum.can.areas || !vacuum.fanSpeeds.isEmpty { RoundAction(label: "Rooms", symbol: "ellipsis", size: small ? 32 : 40) { open(tile.id) } }
                }
                .frame(maxWidth: .infinity)
                .disabled(!vacuum.available)
            }
        }
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(.vacuum(vacuum), command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

/// Start or pause, ringed by the battery, red once it is low.
struct VacuumGo: View {
    let vacuum: Entity<Vacuum>
    var size: CGFloat = 84
    let action: () -> Void

    var body: some View {
        let cleaning = vacuum.state == "cleaning"
        Button {
            Haptics.tap()
            action()
        } label: {
            ZStack {
                if let battery = vacuum.battery {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 4)
                    Circle().trim(from: 0, to: battery / 100)
                        .stroke(battery < 20 ? Color.red : Color.tile("teal"), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: cleaning ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.3))
                    .offset(x: cleaning ? 0 : size * 0.03)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: size - 14, height: size - 14)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .disabled(!vacuum.available)
        .accessibilityLabel(cleaning ? "Pause" : "Start cleaning")
    }
}

/// Everything the vacuum can do: the controls, the rooms to clean, and its suction.
struct VacuumControls: View {
    let vacuum: Entity<Vacuum>
    @Environment(HomeStore.self) private var store
    @State private var areas: [VacuumArea]?
    @State private var areasError: String?
    @State private var chosen: [String] = []
    @State private var error: String?

    var body: some View {
        let cleaning = vacuum.state == "cleaning"
        VStack(spacing: 24) {
            if cleaning ? vacuum.can.pause : vacuum.can.start {
                VacuumGo(vacuum: vacuum, size: 150) { send(.vacuum(cleaning ? "pause" : "start")) }.padding(.top, 12)
            }
            HStack(spacing: 22) {
                if vacuum.can.dock { RoundAction(label: "Dock", symbol: "house", disabled: vacuum.state == "docked") { send(.vacuum("dock")) } }
                if vacuum.can.locate { RoundAction(label: "Find", symbol: "location") { send(.vacuum("locate")) } }
                if vacuum.can.spot { RoundAction(label: "Spot", symbol: "sparkles") { send(.vacuum("spot")) } }
                if vacuum.can.stop { RoundAction(label: "Stop", symbol: "stop.fill", disabled: !cleaning) { send(.vacuum("stop")) } }
            }
            if vacuum.can.areas {
                SheetSection(title: "Clean rooms") {
                    if let areasError {
                        Text(areasError).font(.footnote).foregroundStyle(.secondary)
                    } else if let areas, areas.isEmpty {
                        Text("No rooms yet. Map the vacuum's rooms to your areas in its settings in Home Assistant.").font(.footnote).foregroundStyle(.secondary)
                    } else if let areas {
                        FlowChips(items: areas.map { ($0.id, $0.name) }, selected: Set(chosen)) { id in
                            chosen = chosen.contains(id) ? chosen.filter { $0 != id } : chosen + [id]
                        }
                        Button {
                            send(.vacuumAreas(chosen))
                            chosen = []
                        } label: {
                            Label(chosen.count > 1 ? "Clean \(chosen.count) rooms" : "Clean this room", systemImage: "play.fill").font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.onInk)
                        .controlSize(.large)
                        .disabled(chosen.isEmpty)
                    } else {
                        Text("Looking up its map…").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if !vacuum.fanSpeeds.isEmpty {
                SheetSection(title: "Suction") {
                    FlowChips(items: vacuum.fanSpeeds.map { ($0, $0.capitalized) }, selected: Set([vacuum.fanSpeed].compactMap(\.self))) { send(.vacuumFanSpeed($0)) }
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(maxWidth: .infinity)
        .task {
            guard vacuum.can.areas else { return }
            do {
                let reply: VacuumAreas = try await store.fetch(GadgetPaths.device(vacuum.id, "vacuum-areas")) { _ in DemoHome.vacuumAreas }
                areas = reply.areas
            } catch {
                areasError = error.localizedDescription.isEmpty ? "The rooms did not load just now." : error.localizedDescription
            }
        }
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(.vacuum(vacuum), command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

/// Chips that wrap onto as many lines as they need.
struct FlowChips: View {
    let items: [(id: String, label: String)]
    let selected: Set<String>
    let choose: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.id) { item in
                ChoiceChip(label: item.label, selected: selected.contains(item.id)) { choose(item.id) }
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(bounds.width, subviews) {
            for (index, x) in zip(row.indices, row.xs) {
                subviews[index].place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + row.y), proposal: .unspecified)
            }
        }
    }

    private struct Row { var indices: [Int] = []; var xs: [CGFloat] = []; var y: CGFloat; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows = [Row(y: 0)]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if rows[rows.count - 1].width > 0, rows[rows.count - 1].width + spacing + size.width > width {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            let x = rows[rows.count - 1].width == 0 ? 0 : rows[rows.count - 1].width + spacing
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].xs.append(x)
            rows[rows.count - 1].width = x + size.width
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}
