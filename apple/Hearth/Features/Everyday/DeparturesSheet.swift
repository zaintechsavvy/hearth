import SwiftUI

/// Every departure in the next hour and a half, and the stops the tile lists.
struct DeparturesSheet: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @State private var departures: [Departure]?
    @State private var error: String?
    @State private var choosing = false

    private var stops: [TransitStop] { tile.options.stops ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if store.snapshot?.transitReady != true {
                ContentUnavailableView("Connect Transitland", systemImage: "bus", description: Text("Add a free Transitland key, or try sample times, in Hearth on the web."))
            } else if stops.isEmpty || choosing {
                StopPicker(initial: stops) { chosen in
                    choosing = false
                    Task { try? await store.saveOptions(tile.id) { $0.stops = chosen } }
                }
            } else {
                DeparturesHeader(stops: stops, sample: store.snapshot?.transitSample == true)
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    DepartureRows(departures: departures, error: error, stops: stops, limit: 20, now: context.date)
                }
                .padding(16)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
                Button { choosing = true } label: { Label("Change stops", systemImage: "mappin.and.ellipse") }
                    .buttonStyle(.glass)
            }
        }
        .padding(.top, 8)
        .task(id: stops) {
            guard !stops.isEmpty else { return }
            do { departures = try await DepartureRows.load(store, stops); error = nil } catch { self.error = error.localizedDescription }
        }
    }
}

private struct StopPicker: View {
    let initial: [TransitStop]
    let save: ([TransitStop]) -> Void
    @Environment(HomeStore.self) private var store
    @State private var query = ""
    @State private var chosen: [TransitStop] = []
    @State private var found: StopList?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose your stops").font(.headline.weight(.medium))
            Text("Pick up to four. The tile lists what leaves next from all of them.").font(.subheadline).foregroundStyle(.secondary)
            TextField("Stop name, station, or street", text: $query)
                .autocorrectionDisabled()
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
            if !chosen.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(chosen, id: \.key) { stop in
                            Button { chosen.removeAll { $0.key == stop.key } } label: {
                                Label(stop.name, systemImage: "xmark").labelStyle(TrailingIcon()).font(.caption.weight(.medium))
                            }
                            .buttonStyle(.glass)
                        }
                    }
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
            if let found {
                if found.stops.isEmpty {
                    Text(query.isEmpty ? (found.near ? "No stops within a short walk. Search by name instead." : "Search by name to find a stop.") : "No stops match that.").font(.footnote).foregroundStyle(.secondary)
                } else if query.isEmpty, found.near {
                    Text("Near home").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                ForEach(found.stops) { stop in row(stop) }
            }
            Button {
                Haptics.tap()
                save(chosen)
            } label: {
                Text(chosen.count == 1 ? "Show this stop" : "Show these stops").font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(.onInk)
            .controlSize(.large)
            .disabled(chosen.isEmpty)
        }
        .onAppear { if chosen.isEmpty { chosen = initial } }
        .task(id: query) {
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            let text = query.trimmingCharacters(in: .whitespaces)
            do {
                found = try await store.fetch("/api/transit/stops?q=\(text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")") { _ in DemoHome.stops(text) }
                error = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func row(_ stop: StopChoice) -> some View {
        let on = chosen.contains { $0.key == stop.key }
        let meta = [stop.distance.map { $0 < 1000 ? "\(Int($0)) m" : String(format: "%.1f km", $0 / 1000) }, stop.routes.isEmpty ? nil : stop.routes.joined(separator: ", ")].compactMap(\.self).joined(separator: " · ")
        return Button {
            Haptics.tick()
            if on { chosen.removeAll { $0.key == stop.key } } else if chosen.count < 4 { chosen.append(TransitStop(key: stop.key, name: stop.name)) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.name + (stop.code.map { " · \($0)" } ?? "")).font(.body.weight(.medium))
                    if !meta.isEmpty { Text(meta).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "plus.circle").font(.title3).foregroundStyle(on ? Color(hex: "#16a34a") : .secondary)
            }
            .padding(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!on && chosen.count >= 4)
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) { configuration.title; configuration.icon.imageScale(.small) }
    }
}
