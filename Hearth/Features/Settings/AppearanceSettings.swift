import PhotosUI
import SwiftUI

/// Theme, background, accent, and tiles on this screen, with the background saved for every screen this person uses.
struct AppearanceSettings: View {
    @Environment(AppModel.self) private var app
    @AppStorage("theme") private var theme = ThemePreference.system
    @AppStorage(Accent.key) private var accent = Accent.neutral
    @AppStorage(Haptics.key) private var haptics = true

    var body: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: 0) {
                    ForEach([ThemePreference.light, .dark, .system]) { option in
                        ThemeChoice(option: option, chosen: theme == option) { Haptics.tick(); theme = option }
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 8)
            }
            Section {
                NavigationLink { BackgroundPage() } label: { LabeledContent("Background", value: BackgroundPage.name(app.background)) }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Accent")
                    HStack(spacing: 0) {
                        ForEach(Accent.allCases) { option in
                            AccentDot(option: option, chosen: accent == option) { Haptics.tick(); accent = option }.frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                Toggle("Haptics", isOn: $haptics)
            }
            Section {
                NavigationLink("Advanced") { AppearanceAdvanced() }
            }
        }
        .calmChange(theme)
        .calmChange(accent)
    }
}

/// Light, dark, or automatic, each a small screen of itself with a tick under it, as Display & Brightness shows them.
private struct ThemeChoice: View {
    let option: ThemePreference
    let chosen: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var width = 58.0

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                HStack(spacing: 0) {
                    if option != .dark { screen(dark: false) }
                    if option != .light { screen(dark: true) }
                }
                .frame(width: width, height: width * 2)
                .clipShape(.rect(cornerRadius: width * 0.22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: width * 0.22, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
                Text(option == .system ? "Automatic" : option.title).font(.subheadline)
                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.tertiaryLabel)))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option == .system ? "Automatic" : option.title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func screen(dark: Bool) -> some View {
        let tile = dark ? Color.white.opacity(0.16) : Color.black.opacity(0.08)
        return (dark ? Color(white: 0.08) : Color(white: 0.97))
            .overlay(alignment: .top) {
                VStack(spacing: width * 0.06) {
                    ForEach(0..<3, id: \.self) { _ in
                        HStack(spacing: width * 0.06) {
                            RoundedRectangle(cornerRadius: width * 0.06).fill(tile)
                            RoundedRectangle(cornerRadius: width * 0.06).fill(tile)
                        }
                        .frame(height: width * 0.32)
                    }
                }
                .frame(width: width - width * 0.24)
                .padding(.top, width * 0.3)
            }
            .frame(width: option == .system ? width / 2 : width, alignment: dark ? .trailing : .leading)
            .clipped()
    }
}

/// One accent as a dot, ringed when chosen. Neutral is ink.
private struct AccentDot: View {
    let option: Accent
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(option.color ?? .primary)
                .frame(width: 26, height: 26)
                .padding(4)
                .overlay(Circle().strokeBorder(option.color ?? .primary, lineWidth: chosen ? 2 : 0))
                .frame(minWidth: 36, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Tiles and pages by time of day, which most screens never change.
private struct AppearanceAdvanced: View {
    @AppStorage(TileStyle.key) private var style = TileStyle.frosted
    @AppStorage(TileStyle.opacityKey) private var opacity = 0.0

    var body: some View {
        let shown = opacity > 0 ? opacity : style.opacity
        Form {
            Section {
                Picker("Tiles", selection: Binding(get: { style }, set: { style = $0; opacity = 0 })) {
                    ForEach(TileStyle.allCases) { Text($0.title).tag($0) }
                }
                VStack(spacing: 6) {
                    LabeledContent("Opacity") { Text("\(Int((shown * 100).rounded()))%").monospacedDigit() }
                    Slider(value: Binding(get: { shown }, set: { opacity = $0 }), in: 0.1...1, step: 0.05)
                        .accessibilityLabel("Tile opacity")
                }
            } header: {
                Text("Tiles")
            } footer: {
                Text("How much of the background shows through tiles that are off. Choosing a style resets it.")
            }
            PageTimes()
        }
        .calmChange(style)
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The background on every screen: presets, gradients, your own gradient or photo, and how a photo is softened.
private struct BackgroundPage: View {
    @Environment(AppModel.self) private var app
    @Environment(SettingsModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var picked: PhotosPickerItem?
    @State private var choosingPhoto = false
    @State private var uploading = false
    @State private var error: String?
    @State private var top = Color(hex: "#0f2a5c")
    @State private var bottom = Color(hex: "#7fb2f0")
    @State private var blur = 8.0
    @State private var dim = 0.15

    private static let presets: [(id: String, name: String)] = [
        ("lake", "Lake"), ("studio", "Studio"), ("linen", "Linen"), ("slate", "Slate"),
        ("graphite", "Graphite"), ("nightfall", "Nightfall"), ("orchid", "Orchid"), ("blush", "Blush"),
    ]
    private static let meshes: Set = ["graphite", "nightfall", "orchid", "blush"]
    private static let samples: [(name: String, colors: [String])] = [("Ocean", ["#0f2a5c", "#7fb2f0"]), ("Forest", ["#1d3b2a", "#a9c5a0"]), ("Sunset", ["#9a3412", "#fdba74"])]

    static func name(_ background: SyncedBackground) -> String {
        switch background.wallpaper {
        case "photo": "Photo"
        case "gradient": samples.first { $0.colors == background.gradient?.colors }?.name ?? "My Gradient"
        default: presets.first { $0.id == background.wallpaper }?.name ?? background.wallpaper.capitalized
        }
    }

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
        let dark = scheme == .dark
        let current = app.background
        let own = current.wallpaper == "gradient" && !Self.samples.contains { $0.colors == current.gradient?.colors }
        Form {
            grid("Presets", footer: dark ? nil : "Graphite, Nightfall, Orchid and Blush drift in dark mode.") {
                ForEach(Self.presets.filter { dark || !Self.meshes.contains($0.id) }, id: \.id) { preset in
                    swatch(preset.name, selected: current.wallpaper == preset.id) { preview(preset.id, dark: dark) } action: {
                        choose(SyncedBackground(wallpaper: preset.id, gradient: nil, photo: nil), gradient: nil)
                    }
                }
            }
            grid("Gradients", footer: nil) {
                ForEach(Self.samples, id: \.name) { sample in
                    let made = Self.gradient(id: sample.name.lowercased(), name: sample.name, colors: sample.colors)
                    swatch(sample.name, selected: current.wallpaper == "gradient" && current.gradient?.colors == sample.colors) { Wallpaper(background: made.background, photo: nil) } action: {
                        choose(made.background, gradient: made.json)
                    }
                }
                if own { swatch("My Gradient", selected: true) { Wallpaper(background: current, photo: nil) } action: {} }
                if current.wallpaper == "photo", let photo = app.photo {
                    swatch("Photo", selected: true) { Image(uiImage: photo).resizable().scaledToFill() } action: {}
                }
            }
            Section {
                ColorPicker("Top", selection: $top, supportsOpacity: false)
                ColorPicker("Bottom", selection: $bottom, supportsOpacity: false)
                Button("Use These Colours") { chooseOwnGradient() }
            } header: {
                Text("Your Gradient")
            }
            Section {
                Button(uploading ? "Uploading…" : "Choose Photo…") { choosingPhoto = true }.disabled(uploading)
                if current.wallpaper == "photo" {
                    slider("Blur", "\(Int(blur)) pt", $blur, 0...24, 1)
                    slider("Dim", "\(Int((dim * 100).rounded()))%", $dim, 0...0.7, 0.05)
                }
            } header: {
                Text("Your Photo")
            } footer: {
                Text(error ?? "Moving backgrounds hold still when Reduce Motion is on.").foregroundStyle(error == nil ? Color.secondary : .red)
            }
            if model.settings?.owner == true {
                Section {
                    Toggle("Share with Household", isOn: Binding(get: { model.settings?.shareBackground == true }, set: { share in
                        Task { await model.send("background", "PATCH", ["share": .bool(share)]) { $0.shareBackground = share } }
                    }))
                } footer: {
                    Text("Everyone in your home sees this background.")
                }
            }
        }
        .calmChange(app.background)
        .calmChange(error)
        .calmChange(uploading)
        .navigationTitle("Background")
        .navigationBarTitleDisplayMode(.inline)
        .photosPicker(isPresented: $choosingPhoto, selection: $picked, matching: .images)
        .onAppear {
            blur = app.background.photo?.blur ?? 8
            dim = app.background.photo?.dim ?? 0.15
            if let colors = app.background.gradient?.colors, colors.count == 2 { top = Color(hex: colors[0]); bottom = Color(hex: colors[1]) }
        }
        .onChange(of: picked) { _, item in if let item { upload(item) } }
    }

    private func grid(_ title: String, footer: String?, @ViewBuilder items: () -> some View) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12, alignment: .top)], alignment: .leading, spacing: 14, content: items)
                .padding(.vertical, 8)
        } header: {
            Text(title)
        } footer: {
            if let footer { Text(footer) }
        }
    }

    private func slider(_ title: String, _ value: String, _ amount: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double) -> some View {
        VStack(spacing: 6) {
            LabeledContent(title) { Text(value).monospacedDigit() }
            Slider(value: amount, in: range, step: step) { if !$0 { tunePhoto() } }.accessibilityLabel(title)
        }
    }

    private func swatch(_ name: String, selected: Bool, @ViewBuilder preview: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) { SwatchTile(name: name, selected: selected, preview: preview) }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Each preset as the web's swatch draws it, rather than the full background squeezed down.
    @ViewBuilder private func preview(_ id: String, dark: Bool) -> some View {
        let stills: [String: (top: String, bottom: String, glow: String)] = dark
            ? ["studio": ("#0d0e0f", "#0d0e0f", "#3c3d3f"), "linen": ("#120f0c", "#120f0c", "#47403a"), "slate": ("#0b0e13", "#0b0e13", "#2f3a47")]
            : ["studio": ("#fdfdfe", "#f4f5f6", "#ffffff"), "linen": ("#f7f3ee", "#e6ddd2", "#ffffff"), "slate": ("#f0f3f7", "#dbe1e9", "#ffffff")]
        if id == "lake" {
            Image("Lake").resizable().scaledToFill()
        } else if let still = stills[id] {
            LinearGradient(colors: [Color(hex: still.top), Color(hex: still.bottom)], startPoint: .top, endPoint: .bottom)
                .overlay(RadialGradient(colors: [Color(hex: still.glow), Color(hex: still.glow).opacity(0)], center: .top, startRadius: 0, endRadius: 110))
        } else {
            Wallpaper(background: SyncedBackground(wallpaper: id, gradient: nil, photo: nil), photo: nil).environment(\.colorScheme, .dark)
        }
    }

    private func choose(_ next: SyncedBackground, gradient: JSONValue?, image: UIImage? = nil) {
        Haptics.tick()
        Task {
            do { try await app.choose(next, gradient: gradient, photo: image); error = nil } catch { self.error = error.localizedDescription }
        }
    }

    private func chooseOwnGradient() {
        let colors = [top, bottom].map(\.hex)
        let made = Self.gradient(id: "own-\(colors.joined().replacingOccurrences(of: "#", with: ""))", name: "My gradient", colors: colors)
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

/// A background as a small swatch of itself over its name, ringed in the accent when chosen.
private struct SwatchTile<Preview: View>: View {
    let name: String
    let selected: Bool
    @ViewBuilder var preview: Preview

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 6) {
            Color.clear
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay { preview }
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
                .padding(3)
                .overlay { if selected { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.tint, lineWidth: 2.5) } }
            Text(name).font(.footnote).foregroundStyle(selected ? .primary : .secondary)
        }
        .contentShape(.rect)
    }
}

/// Pages this screen shows by time of day. A window starts its page and hands back to the first page when it ends.
private struct PageTimes: View {
    @Environment(HomeStore.self) private var store
    @State private var rules = PageSchedule.rules

    private var pages: [DashboardPage] { store.snapshot?.pages ?? [] }

    var body: some View {
        Section {
            if pages.count > 1 {
                ForEach($rules) { $rule in
                    VStack(spacing: 10) {
                        Picker("Page", selection: $rule.pageId) { ForEach(pages) { Text($0.name).tag($0.id) } }
                        HStack {
                            DatePicker("From", selection: time($rule.from), displayedComponents: .hourAndMinute)
                            DatePicker("Until", selection: time($rule.to), displayedComponents: .hourAndMinute)
                        }
                    }
                }
                .onDelete { rules.remove(atOffsets: $0) }
                AddRow(title: "Add Time") { rules.append(PageRule(pageId: pages[pages.count - 1].id, from: "22:00", to: "07:00")) }
            }
        } header: {
            Text("Pages by Time of Day")
        } footer: {
            Text(pages.count > 1 ? "This screen shows a page while its time lasts, then goes back to the first page." : "Add a second dashboard page, such as Night, to switch pages by time.")
        }
        .calmChange(rules)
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
