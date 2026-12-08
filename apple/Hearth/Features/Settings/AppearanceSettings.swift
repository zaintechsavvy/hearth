import PhotosUI
import SwiftUI

/// Theme, background, accent, and tiles on this screen, with the background saved for every screen this person uses.
struct AppearanceSettings: View {
    @Environment(AppModel.self) private var app
    @Environment(SettingsModel.self) private var model
    @AppStorage("theme") private var theme = ThemePreference.system
    @AppStorage(Accent.key) private var accent = Accent.neutral
    @AppStorage(TileStyle.key) private var style = TileStyle.frosted
    @AppStorage(TileStyle.opacityKey) private var opacity = 0.0
    @AppStorage(Haptics.key) private var haptics = true
    @State private var picked: PhotosPickerItem?
    @State private var uploading = false
    @State private var error: String?
    @State private var top = Color(hex: "#0f2a5c")
    @State private var bottom = Color(hex: "#7fb2f0")
    @State private var blur = 8.0
    @State private var dim = 0.15

    var body: some View {
        Form {
            Section {
                Picker("Theme", selection: $theme) {
                    ForEach(ThemePreference.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Theme")
            } footer: {
                Text("System follows your device.")
            }
            Section {
                BackgroundGrid { choose($0, gradient: $1) }
                    .padding(.vertical, 6)
                let title = uploading ? "Uploading photo" : "Choose a photo"
                PhotosPicker(selection: $picked, matching: .images) { Label(title, systemImage: "photo.on.rectangle") }
                .disabled(uploading)
                if app.background.wallpaper == "photo" {
                    LabeledContent("Blur", value: "\(Int(blur)) px")
                    Slider(value: $blur, in: 0...24, step: 1) { if !$0 { tunePhoto() } }
                    LabeledContent("Dim", value: "\(Int(dim * 100))%")
                    Slider(value: $dim, in: 0...0.7, step: 0.05) { if !$0 { tunePhoto() } }
                }
                DisclosureGroup("Your own gradient") {
                    ColorPicker("Top", selection: $top, supportsOpacity: false)
                    ColorPicker("Bottom", selection: $bottom, supportsOpacity: false)
                    Button("Use this gradient") { chooseOwnGradient() }
                }
                if model.settings?.owner == true {
                    Toggle("Share my background with the household", isOn: Binding(get: { model.settings?.shareBackground == true }, set: { share in
                        Task { await model.send("background", "PATCH", ["share": .bool(share)]) { $0.shareBackground = share } }
                    }))
                }
            } header: {
                Text("Background")
            } footer: {
                Text(error ?? "Drifting backgrounds show in dark mode. Your background follows you to every screen you sign in on.")
                    .foregroundStyle(error == nil ? Color.secondary : .red)
            }
            Section {
                Picker("Accent", selection: $accent) {
                    ForEach(Accent.allCases) { option in
                        Label { Text(option.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(option.color ?? .primary) }.tag(option)
                    }
                }
                Toggle("Vibrate on taps", isOn: $haptics)
            } footer: {
                Text("The accent tints switches, sliders, and selected controls.")
            }
            MoreOptions {
                Picker("Tiles", selection: Binding(get: { style }, set: { style = $0; opacity = 0 })) {
                    ForEach(TileStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                LabeledContent("Tile opacity", value: "\(Int((opacity > 0 ? opacity : style.opacity) * 100))%")
                Slider(value: Binding(get: { opacity > 0 ? opacity : style.opacity }, set: { opacity = $0 }), in: 0.1...1, step: 0.05)
                Text("How much of the background shows through tiles that are off. Clear lets more through; solid is easiest to read. Picking a style resets it.")
                    .font(.footnote).foregroundStyle(.secondary)
                PageTimes()
            }
            SettingsError()
        }
        .navigationTitle("Appearance")
        .onAppear {
            blur = app.background.photo?.blur ?? 8
            dim = app.background.photo?.dim ?? 0.15
        }
        .onChange(of: picked) { _, item in if let item { upload(item) } }
    }

    private func choose(_ next: SyncedBackground, gradient: JSONValue?, image: UIImage? = nil) {
        Haptics.tick()
        Task {
            do { try await app.choose(next, gradient: gradient, photo: image); error = nil } catch { self.error = error.localizedDescription }
        }
    }

    private func chooseOwnGradient() {
        let colors = [top, bottom].map(\.hex)
        let made = BackgroundGrid.gradient(id: "own-\(colors.joined().replacingOccurrences(of: "#", with: ""))", name: "My gradient", colors: colors)
        choose(made.background, gradient: made.json)
    }

    private func tunePhoto() {
        guard let photo = app.background.photo else { return }
        choose(SyncedBackground(wallpaper: "photo", gradient: app.background.gradient, photo: .init(id: photo.id, blur: blur, dim: dim)), gradient: nil, image: app.photo)
    }

    /// Sends the photo at most 2560 points on its longer side, as the web resizes before uploading.
    private func upload(_ item: PhotosPickerItem) {
        uploading = true
        Task {
            defer { uploading = false; picked = nil }
            guard let data = try? await item.loadTransferable(type: Data.self), let original = UIImage(data: data) else { error = "That photo could not be opened."; return }
            let scale = min(1, 2560 / max(original.size.width, original.size.height))
            let size = CGSize(width: (original.size.width * scale).rounded(), height: (original.size.height * scale).rounded())
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in original.draw(in: CGRect(origin: .zero, size: size)) }
            guard let jpeg = image.jpegData(compressionQuality: 0.82) else { return }
            do {
                let id = try await app.client?.uploadPhoto(jpeg, width: Int(size.width), height: Int(size.height)) ?? "device-photo"
                choose(SyncedBackground(wallpaper: "photo", gradient: app.background.gradient, photo: .init(id: id, blur: blur, dim: dim)), gradient: nil, image: image)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// The built-in backgrounds and the gradient samples, each a small swatch of itself.
private struct BackgroundGrid: View {
    let choose: (SyncedBackground, JSONValue?) -> Void
    @Environment(AppModel.self) private var app

    private static let presets: [(id: String, name: String)] = [
        ("lake", "Lake"), ("studio", "Studio"), ("linen", "Linen"), ("slate", "Slate"),
        ("graphite", "Graphite"), ("nightfall", "Nightfall"), ("orchid", "Orchid"), ("blush", "Blush"),
    ]
    private static let samples: [(name: String, colors: [String])] = [("Ocean", ["#0f2a5c", "#7fb2f0"]), ("Forest", ["#1d3b2a", "#a9c5a0"]), ("Sunset", ["#9a3412", "#fdba74"])]

    /// A gradient as the web saves it, with darker night colours worked out the way the web dims them.
    static func gradient(id: String, name: String, colors: [String]) -> (background: SyncedBackground, json: JSONValue) {
        let night = colors.map { Color(hex: $0).mix(with: .black, by: 0.45).hex }
        let json: JSONValue = .object([
            "id": .string(id), "name": .string(name), "colors": .array(colors.map(JSONValue.string)), "style": .string("smooth"),
            "motion": .number(0.25), "swirl": .number(0.15), "distortion": .number(0.5), "grain": .bool(false), "dimAtNight": .bool(true),
            "night": .array(night.map(JSONValue.string)),
        ])
        return (SyncedBackground(wallpaper: "gradient", gradient: .init(colors: colors, dimAtNight: true, night: night), photo: nil), json)
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 12)], spacing: 12) {
            ForEach(Self.presets, id: \.id) { preset in
                let next = SyncedBackground(wallpaper: preset.id, gradient: nil, photo: nil)
                swatch(preset.name, Wallpaper(background: next, photo: nil).environment(\.colorScheme, ["graphite", "nightfall", "orchid", "blush"].contains(preset.id) ? .dark : .light),
                       selected: app.background.wallpaper == preset.id) { choose(next, nil) }
            }
            ForEach(Self.samples, id: \.name) { sample in
                let made = Self.gradient(id: sample.name.lowercased(), name: sample.name, colors: sample.colors)
                swatch(sample.name, Wallpaper(background: made.background, photo: nil), selected: app.background.wallpaper == "gradient" && app.background.gradient?.colors == sample.colors) { choose(made.background, made.json) }
            }
        }
    }

    private func swatch(_ name: String, _ preview: some View, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview
                    .frame(height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 3 : 1))
                Text(name).font(.caption).foregroundStyle(selected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Pages this screen shows by time of day. A window starts its page and hands back to the first page when it ends.
private struct PageTimes: View {
    @Environment(HomeStore.self) private var store
    @State private var rules = PageSchedule.rules

    private var pages: [DashboardPage] { store.snapshot?.pages ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingRow(title: "Pages by time of day", detail: pages.count > 1 ? "This screen switches to a page while its time lasts, then back to the first page." : "Add a second dashboard page, such as Night, to switch pages by time.")
            if pages.count > 1 {
                ForEach($rules) { $rule in
                    HStack {
                        Picker("Page", selection: $rule.pageId) { ForEach(pages) { Text($0.name).tag($0.id) } }.labelsHidden()
                        DatePicker("From", selection: time($rule.from), displayedComponents: .hourAndMinute).labelsHidden()
                        Text("to").foregroundStyle(.secondary)
                        DatePicker("Until", selection: time($rule.to), displayedComponents: .hourAndMinute).labelsHidden()
                        Spacer(minLength: 0)
                        Button("Remove this time", systemImage: "xmark.circle.fill") { rules.removeAll { $0.id == rule.id } }
                            .labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.plain)
                    }
                }
                Button("Add a time") { rules.append(PageRule(pageId: pages[pages.count - 1].id, from: "22:00", to: "07:00")) }
            }
        }
        .padding(.vertical, 4)
        .onChange(of: rules) { _, next in PageSchedule.rules = next }
    }

    private func time(_ text: Binding<String>) -> Binding<Date> {
        Binding {
            let parts = text.wrappedValue.split(separator: ":").compactMap { Int($0) }
            return Calendar.current.date(bySettingHour: parts.first ?? 0, minute: parts.last ?? 0, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            text.wrappedValue = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
    }
}

extension Color {
    /// `#rrggbb` in sRGB, for saving a colour the way the web does.
    var hex: String {
        let resolved = resolve(in: EnvironmentValues())
        let channel = { (value: Float) in String(format: "%02x", Int((min(1, max(0, value)) * 255).rounded())) }
        return "#" + channel(resolved.red) + channel(resolved.green) + channel(resolved.blue)
    }
}
