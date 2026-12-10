import PhotosUI
import SwiftUI

/// Background, theme and accent, with a small dashboard on top that shows each choice as it is made. The background is
/// saved for every screen this person uses; theme and accent are this device's.
struct AppearanceSettings: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var size
    @AppStorage("theme") private var theme = ThemePreference.system
    @AppStorage(Accent.key) private var accent = Accent.neutral

    var body: some View {
        let options = BackgroundOption.choices(dark: scheme == .dark)
        let custom = !options.contains { $0.matches(app.background) }
        GlassForm {
            Section {
                LivePreview(background: app.background, photo: app.photo)
                    .frame(height: size == .regular ? 240 : 164)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            Section {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: Space.s) {
                        if custom {
                            Thumbnail(name: BackgroundPage.name(app.background), selected: true) { BackgroundPreview(background: app.background, photo: app.photo) }
                        }
                        ForEach(options) { option in
                            Button { app.pick(option) } label: {
                                Thumbnail(name: option.name, selected: option.matches(app.background)) { BackgroundPreview(background: option.background) }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(option.matches(app.background) ? .isSelected : [])
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.xs)
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .listRowInsets(EdgeInsets())
                NavigationLink { BackgroundPage() } label: { Label("Photo or Gradient", systemImage: "photo.on.rectangle") }
            } header: {
                GlassHeader("Background")
            }
            Section {
                LabeledContent {
                    Picker("Theme", selection: $theme) {
                        ForEach([ThemePreference.light, .dark, .system]) { Text($0 == .system ? "Auto" : $0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                } label: {
                    Label("Theme", systemImage: "circle.lefthalf.filled")
                }
                VStack(alignment: .leading, spacing: Space.xs) {
                    Label("Accent", systemImage: "paintbrush.pointed")
                    AccentRow(accent: $accent)
                }
                .padding(.vertical, Space.xxs)
            }
            Section {
                NavigationLink { AppearanceAdvanced() } label: { Label("Advanced", systemImage: "slider.horizontal.3") }
            }
        }
        .listSectionSpacing(Space.l)
        .calmChange(theme)
        .calmChange(accent)
        .calmChange(custom)
    }
}

/// The dashboard in miniature on the current background: the greeting and a row of tiles, one lit in the accent.
private struct LivePreview: View {
    let background: SyncedBackground
    let photo: UIImage?
    @AppStorage(Accent.key) private var accent = Accent.neutral

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 5 ? "Good evening" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
    }

    var body: some View {
        let tile = RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
        ZStack(alignment: .topLeading) {
            BackgroundPreview(background: background, photo: photo, dashboard: false)
                .id(background)
                .transition(.opacity)
            VStack(alignment: .leading, spacing: Space.s) {
                Text(greeting).font(.title2.bold()).environment(\.colorScheme, Wallpaper.isDark(background, scheme: .light) ? .dark : .light)
                HStack(spacing: Space.xs) {
                    tile.fill(TileTone.litGradient(accent.color ?? .tile(nil))).overlay(alignment: .bottomLeading) { label("Pendants", "On", ink: .litInk) }
                    tile.fill(.regularMaterial).overlay(alignment: .bottomLeading) { label("Front door", "Locked", ink: .primary) }
                    tile.fill(.regularMaterial).overlay(alignment: .bottomLeading) { label("Fan", "Off", ink: .primary) }
                }
                .frame(maxWidth: 440)
                .frame(height: 84)
            }
            .padding(Space.l)
        }
        .clipShape(Radius.card())
        .overlay(Radius.card().strokeBorder(.white.opacity(0.22)))
        .shadow(color: .black.opacity(0.14), radius: 16, y: 8)
        .animation(Motion.gentle, value: background)
        .animation(Motion.snappy, value: accent)
        .accessibilityHidden(true)
    }

    private func label(_ title: String, _ state: String, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(state).font(.subheadline.bold())
            Text(title).font(.caption2).opacity(0.7)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(ink)
        .padding(Space.s)
    }
}

/// A background at the size of a small phone screen, over its name, ringed when it is the current one.
private struct Thumbnail<Preview: View>: View {
    let name: String
    let selected: Bool
    @ViewBuilder var preview: Preview
    @ScaledMetric(relativeTo: .body) private var width = 80.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: Space.xs) {
            Color.clear
                .frame(width: width, height: width * 1.4)
                .overlay { preview }
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
                .padding(4)
                .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary, lineWidth: 2.5).opacity(selected ? 1 : 0) }
                .scaleEffect(selected ? 1 : 0.96)
            Text(name).font(.footnote.weight(selected ? .semibold : .regular)).foregroundStyle(selected ? .primary : .secondary).lineLimit(1)
        }
        .frame(width: width + 8)
        .animation(Motion.snappy, value: selected)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }
}

/// Every accent as a dot, the chosen one ringed. Neutral is ink.
private struct AccentRow: View {
    @Binding var accent: Accent
    @ScaledMetric(relativeTo: .body) private var size = 26.0

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Accent.allCases) { option in
                let chosen = accent == option
                Button { Haptics.tick(); accent = option } label: {
                    Circle()
                        .fill((option.color ?? .primary).gradient)
                        .frame(width: size, height: size)
                        .padding(4)
                        .overlay(Circle().strokeBorder(option.color ?? .primary, lineWidth: chosen ? 2 : 0))
                        .scaleEffect(chosen ? 1 : 0.88)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .animation(Motion.snappy, value: accent)
    }
}

/// A background someone can pick, with the gradient body the server saves for a gradient.
@MainActor
struct BackgroundOption: Identifiable {
    let id: String
    let name: String
    let background: SyncedBackground
    var gradient: JSONValue?

    static func choices(dark: Bool) -> [BackgroundOption] {
        let presets = BackgroundPage.presets.filter { dark || !BackgroundPage.meshes.contains($0.id) }.map {
            BackgroundOption(id: $0.id, name: $0.name, background: SyncedBackground(wallpaper: $0.id, gradient: nil, photo: nil))
        }
        let samples = BackgroundPage.samples.map { sample in
            let made = BackgroundPage.gradient(id: sample.name.lowercased(), name: sample.name, colors: sample.colors)
            return BackgroundOption(id: sample.name.lowercased(), name: sample.name, background: made.background, gradient: made.json)
        }
        return presets + samples
    }

    func matches(_ current: SyncedBackground) -> Bool {
        background.wallpaper == current.wallpaper && (current.wallpaper != "gradient" || background.gradient?.colors == current.gradient?.colors)
    }
}

/// A background drawn small: the Lake photo unblurred, anything else as the wallpaper draws it, with a faint dashboard on it
/// so even the plainest still reads as a screen.
struct BackgroundPreview: View {
    let background: SyncedBackground
    var photo: UIImage?
    var dashboard = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Color.clear
            .overlay {
                if background.wallpaper == "lake" {
                    Image("Lake").resizable().scaledToFill()
                } else if background.wallpaper == "photo", let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else {
                    Wallpaper(background: background, photo: nil)
                }
            }
            .overlay { if dashboard { silhouette } }
            .clipped()
    }

    private var silhouette: some View {
        let ink = Wallpaper.isDark(background, scheme: scheme) ? Color.white.opacity(0.26) : Color.black.opacity(0.07)
        return GeometryReader { proxy in
            let unit = proxy.size.width
            VStack(alignment: .leading, spacing: unit * 0.06) {
                Capsule().fill(ink).frame(width: unit * 0.42, height: unit * 0.07)
                Grid(horizontalSpacing: unit * 0.06, verticalSpacing: unit * 0.06) {
                    ForEach(0..<3, id: \.self) { _ in
                        GridRow {
                            ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: unit * 0.07, style: .continuous).fill(ink).aspectRatio(1, contentMode: .fit) }
                        }
                    }
                }
            }
            .padding(unit * 0.12)
            .padding(.top, unit * 0.06)
        }
        .accessibilityHidden(true)
    }
}

extension AppModel {
    func pick(_ option: BackgroundOption) {
        Haptics.tick()
        Task {
            do { try await choose(option.background, gradient: option.gradient) } catch { Haptics.error() }
        }
    }
}

/// Haptics, tiles and pages by time of day, which most screens never change.
private struct AppearanceAdvanced: View {
    @AppStorage(TileStyle.key) private var style = TileStyle.frosted
    @AppStorage(TileStyle.opacityKey) private var opacity = 0.0
    @AppStorage(Haptics.key) private var haptics = true

    var body: some View {
        let shown = opacity > 0 ? opacity : style.opacity
        GlassForm {
            Section {
                Picker("Tiles", selection: Binding(get: { style }, set: { style = $0; opacity = 0 })) {
                    ForEach(TileStyle.allCases) { Text($0.title).tag($0) }
                }
                VStack(spacing: 6) {
                    LabeledContent("Opacity") { Text("\(Int((shown * 100).rounded()))%").monospacedDigit().contentTransition(.numericText()) }
                    Slider(value: Binding(get: { shown }, set: { opacity = $0 }), in: 0.1...1, step: 0.05)
                        .accessibilityLabel("Tile opacity")
                }
            } header: {
                GlassHeader("Tiles")
            } footer: {
                GlassFooter("How much background shows through tiles that are off.")
            }
            if UIDevice.current.userInterfaceIdiom == .phone {
                Section { Toggle("Haptics", isOn: $haptics) }
            }
            PageTimes()
        }
        .calmChange(style)
        .glassTitle("Advanced")
    }
}

/// A photo or a gradient of your own as the background, how a photo is softened, and whether the household shares it.
struct BackgroundPage: View {
    @Environment(AppModel.self) private var app
    @Environment(SettingsModel.self) private var model
    @State private var picked: PhotosPickerItem?
    @State private var choosingPhoto = false
    @State private var uploading = false
    @State private var error: String?
    @State private var top = Color(hex: "#0f2a5c")
    @State private var bottom = Color(hex: "#7fb2f0")
    @State private var blur = 8.0
    @State private var dim = 0.15

    static let presets: [(id: String, name: String)] = [
        ("lake", "Lake"), ("studio", "Studio"), ("linen", "Linen"), ("slate", "Slate"),
        ("graphite", "Graphite"), ("nightfall", "Nightfall"), ("orchid", "Orchid"), ("blush", "Blush"),
    ]
    /// Presets that drift, drawn only in dark mode.
    static let meshes: Set = ["graphite", "nightfall", "orchid", "blush"]
    static let samples: [(name: String, colors: [String])] = [("Ocean", ["#0f2a5c", "#7fb2f0"]), ("Forest", ["#1d3b2a", "#a9c5a0"]), ("Sunset", ["#9a3412", "#fdba74"])]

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
        let current = app.background
        GlassForm {
            Section {
                Button(uploading ? "Uploading…" : current.wallpaper == "photo" ? "Choose Another Photo…" : "Choose Photo…") { choosingPhoto = true }.disabled(uploading)
                if current.wallpaper == "photo" {
                    slider("Blur", "\(Int(blur)) pt", $blur, 0...24, 1)
                    slider("Dim", "\(Int((dim * 100).rounded()))%", $dim, 0...0.7, 0.05)
                }
            } header: {
                GlassHeader("Photo")
            } footer: {
                if let error { GlassFooter(error, color: .red) }
            }
            Section {
                ColorPicker("Top", selection: $top, supportsOpacity: false)
                ColorPicker("Bottom", selection: $bottom, supportsOpacity: false)
                Button("Use These Colours") { chooseOwnGradient() }
            } header: {
                GlassHeader("Gradient")
            }
            if model.settings?.owner == true {
                Section {
                    Toggle("Share with Household", isOn: Binding(get: { model.settings?.shareBackground == true }, set: { share in
                        Task { await model.send("background", "PATCH", ["share": .bool(share)]) { $0.shareBackground = share } }
                    }))
                } footer: {
                    GlassFooter("Everyone in your home sees this background.")
                }
            }
        }
        .calmChange(app.background)
        .calmChange(error)
        .calmChange(uploading)
        .glassTitle("Photo or Gradient")
        .photosPicker(isPresented: $choosingPhoto, selection: $picked, matching: .images)
        .onAppear {
            blur = app.background.photo?.blur ?? 8
            dim = app.background.photo?.dim ?? 0.15
            if let colors = app.background.gradient?.colors, colors.count == 2 { top = Color(hex: colors[0]); bottom = Color(hex: colors[1]) }
        }
        .onChange(of: picked) { _, item in if let item { upload(item) } }
    }

    private func slider(_ title: String, _ value: String, _ amount: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double) -> some View {
        VStack(spacing: 6) {
            LabeledContent(title) { Text(value).monospacedDigit() }
            Slider(value: amount, in: range, step: step) { if !$0 { tunePhoto() } }.accessibilityLabel(title)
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
            GlassHeader("Pages by Time of Day")
        } footer: {
            GlassFooter(pages.count > 1 ? "A page shows while its time lasts, then the first page returns." : "Add a second dashboard page, such as Night, to switch pages by time.")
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
