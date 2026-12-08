import SwiftUI

/// The first run, as the web's welcome: connect Home Assistant, open the demo home, or open it from a template.
struct WelcomeView: View {
    var onDone: () -> Void = {}
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var model: SettingsModel?
    @State private var connecting = false
    @State private var templates: [LayoutTemplate] = []
    @State private var busy: String?
    @State private var error: String?

    private static let steps = [
        ("Connect", "Pair Home Assistant or a Matter server. Your devices come straight in."),
        ("Arrange", "Add the tiles you reach for and drag them where you like."),
        ("Hang it up", "Turn on wall tablet mode, pick a resting clock, and let it wake when someone walks by."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Welcome home\(app.account.map { ", \($0.firstName)" } ?? "")").font(.largeTitle.weight(.medium))
                Text("Bring in your own devices, or look around a sample home first.").font(.subheadline).foregroundStyle(.secondary)
            }
            .onBackground()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) { choices }
                VStack(spacing: 16) { choices }
            }
            if !templates.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Or open the demo home from a template").font(.headline.weight(.medium)).onBackground()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(templates) { template in
                                Button { openDemo(template) } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(template.name).font(.subheadline.weight(.medium))
                                        Text(template.description).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                                    }
                                    .frame(width: 200, alignment: .leading)
                                    .padding(14)
                                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
                                }
                                .buttonStyle(.plain)
                                .disabled(busy != nil)
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)").font(.footnote.weight(.semibold)).frame(width: 24, height: 24).background(Circle().fill(Color.primary.opacity(0.1)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.0).font(.subheadline.weight(.medium))
                            Text(step.1).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
            if !store.isDemo, let url = URL(string: app.server) {
                Link(destination: url.appending(path: "guide")) { Label("How setting up goes", systemImage: "safari") }
                    .buttonStyle(.glass)
            }
        }
        .sheet(isPresented: $connecting) {
            if let model { AddConnectionSheet { onDone() }.environment(model) }
        }
        .task {
            model = model ?? SettingsModel(store: store)
            templates = (try? await store.templates()) ?? []
        }
    }

    @ViewBuilder private var choices: some View {
        choice("Connect your home", "house", "Home Assistant, a Matter server, or RTSP cameras through go2rtc. You build the dashboard after.", "Add a connection", prominent: true) { connecting = true }
        choice("Explore the demo home", "sparkles", "Simulated lights, fans, locks, a garage door, and a thermostat you can try right away.", busy == "demo" ? "Opening" : "Open the demo home", prominent: false) { openDemo(nil) }
    }

    private func choice(_ title: String, _ symbol: String, _ detail: String, _ action: String, prominent: Bool, run: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).font(.title2)
            Text(title).font(.headline.weight(.medium))
            Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Group {
                if prominent {
                    Button(action: run) { Text(action).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(.onInk)
                } else {
                    Button(action: run) { Text(action).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                }
            }
            .controlSize(.large)
            .disabled(busy != nil)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: Tiles.radius))
    }

    /// Adds the server's demo home, which fills an empty dashboard itself; a template then replaces those tiles.
    private func openDemo(_ template: LayoutTemplate?) {
        guard let model else { return }
        busy = "demo"
        Task {
            defer { busy = nil }
            if !store.isDemo, await model.send("integrations", "POST", ["kind": .string("demo"), "name": .string("Demo home")]) == nil {
                error = model.error
                return
            }
            if let template, let page = store.snapshot?.pages.first, let filled = try? await store.templates().first(where: { $0.id == template.id }) {
                try? await store.saveLayout(pageId: page.id, tiles: DashboardLayout.resolve(filled.tiles, devices: store.snapshot?.devices ?? []))
            }
            Haptics.success()
            onDone()
        }
    }
}
