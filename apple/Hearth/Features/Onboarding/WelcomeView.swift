import SwiftUI

/// The first run, as the web's welcome: connect a home, or open the demo home, optionally from a template.
struct WelcomeView: View {
    var onDone: () -> Void = {}
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var model: SettingsModel?
    @State private var connecting = false
    @State private var templates: [LayoutTemplate] = []
    @State private var busy: String?
    @State private var error: String?

    var body: some View {
        VStack(spacing: Space.l) {
            VStack(spacing: Space.xs) {
                Text("Welcome home\(app.account.map { ", \($0.firstName)" } ?? "")").font(.largeTitle.bold())
                Text("Bring in your own devices, or look around a sample home first.").font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.top, Space.l)
            .onBackground()
            if sizeClass == .regular {
                HStack(alignment: .top, spacing: Space.m) { choices }.fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: Space.m) { choices }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            if !templates.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Or start the demo from a template").font(.subheadline).foregroundStyle(.secondary).onBackground()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(templates) { template in
                                Button { openDemo(template) } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(template.name).font(.subheadline.weight(.medium))
                                        Text(template.description).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                                    }
                                    .frame(width: 180, alignment: .leading)
                                    .padding(14)
                                    .contentShape(.rect(cornerRadius: 20))
                                }
                                .buttonStyle(.plain)
                                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
                                .disabled(busy != nil)
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
            }
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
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
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.xs)
            Button(action: run) {
                Text(action)
                    .font(.body.weight(.medium))
                    .foregroundStyle(prominent ? Color(uiColor: .systemBackground) : .primary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Capsule().fill(prominent ? Color(uiColor: .label) : Color(uiColor: .systemBackground).opacity(0.8)))
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .disabled(busy != nil)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
