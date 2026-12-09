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
    @State private var ownGradient = false

    var body: some View {
        SettingsPage(title: "Appearance", description: "Theme, background, and tiles on this screen.") {
            SettingsPanel {
                ChoiceRow(title: "Theme", meta: "System follows your device.", options: ThemePreference.allCases.map { ($0, $0.title) }, selection: $theme)
                StackedRow(title: "Background", meta: error ?? "Moving ones hold still when reduced motion is on.") {
                    BackgroundGrid(photoPicker: $picked, uploading: uploading, ownGradient: $ownGradient) { choose($0, gradient: $1) }
                    if ownGradient {
                        HStack(spacing: 16) {
                            ColorPicker("Top", selection: $top, supportsOpacity: false).fixedSize()
                            ColorPicker("Bottom", selection: $bottom, supportsOpacity: false).fixedSize()
                            Spacer(minLength: 0)
                            Button("Use this gradient") { chooseOwnGradient(); ownGradient = false }.buttonStyle(.settings(small: true))
                        }
                        .font(.subheadline.weight(.medium))
                    }
                    if app.background.wallpaper == "photo" {
                        SettingsSlider(title: "Blur", value: "\(Int(blur)) px", amount: $blur, range: 0...24, onCommit: tunePhoto)
                        SettingsSlider(title: "Dim", value: "\(Int(dim * 100))%", amount: $dim, range: 0...0.7, step: 0.05, onCommit: tunePhoto)
                    }
                    if model.settings?.owner == true {
                        SettingsToggle(title: "Share my background with the household", isOn: Binding(get: { model.settings?.shareBackground == true }, set: { share in
                            Task { await model.send("background", "PATCH", ["share": .bool(share)]) { $0.shareBackground = share } }
                        }))
                    }
                }
                PanelRow(title: "Accent", meta: "Switches, sliders, and selected controls.") {
                    SettingsMenu(title: accent.title) {
                        Picker("Accent", selection: $accent) {
                            ForEach(Accent.allCases) { option in
                                Label { Text(option.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(option.color ?? .primary) }.tag(option)
                            }
                        }
                    }
                }
                PanelRow(title: "Vibrate on taps", meta: "On phones that can.") {
                    Toggle("Vibrate on taps", isOn: $haptics).labelsHidden()
                }
                MoreOptions {
                    StackedRow(title: "Tiles", meta: "Clear lets more of the background through; solid is easiest to read.") {
                        SegmentedChoice(options: TileStyle.allCases.map { ($0, $0.title) }, selection: Binding(get: { style }, set: { style = $0; opacity = 0 }))
                        SettingsSlider(title: "Tile opacity", value: "\(Int(((opacity > 0 ? opacity : style.opacity) * 100).rounded()))%",
                                       amount: Binding(get: { opacity > 0 ? opacity : style.opacity }, set: { opacity = $0 }), range: 0.1...1, step: 0.05)
                        Text("How much of the background shows through tiles that are off. Picking a style resets it.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    PageTimes()
                }
            }
            SettingsError()
        }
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

/// The web's background picker: the presets, the gradient samples, and your own, each a swatch with its name and a note.
private struct BackgroundGrid: View {
    @Binding var photoPicker: PhotosPickerItem?
    let uploading: Bool
    @Binding var ownGradient: Bool
    let choose: (SyncedBackground, JSONValue?) -> Void
    @State private var choosingPhoto = false
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    private static let presets: [(id: String, name: String, note: String)] = [
        ("lake", "Lake", "Dusk over the water"), ("studio", "Studio", "Neutral grey"), ("linen", "Linen", "Warm stone"), ("slate", "Slate", "Cool blue grey"),
        ("graphite", "Graphite", "Drifting charcoal"), ("nightfall", "Nightfall", "Drifting blue"), ("orchid", "Orchid", "Drifting violet"), ("blush", "Blush", "Drifting rose"),
    ]
    private static let meshes: Set = ["graphite", "nightfall", "orchid", "blush"]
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

    private var columns: [GridItem] { [GridItem(.adaptive(minimum: 120), spacing: 12, alignment: .top)] }

    var body: some View {
        let dark = scheme == .dark
        let current = app.background
        let own = current.wallpaper == "gradient" && !Self.samples.contains { $0.colors == current.gradient?.colors }
        VStack(alignment: .leading, spacing: 16) {
            group("Presets") {
                ForEach(Self.presets.filter { dark || !Self.meshes.contains($0.id) }, id: \.id) { preset in
                    let next = SyncedBackground(wallpaper: preset.id, gradient: nil, photo: nil)
                    swatch(preset.name, preset.note, selected: current.wallpaper == preset.id) { preview(preset.id, dark: dark) } action: { choose(next, nil) }
                }
            } note: {
                if !dark { Text("The drifting backgrounds appear in dark mode.").font(.caption).foregroundStyle(.secondary) }
            }
            group("Gradients") {
                ForEach(Self.samples, id: \.name) { sample in
                    let made = Self.gradient(id: sample.name.lowercased(), name: sample.name, colors: sample.colors)
                    swatch(sample.name, "Two-tone", selected: current.wallpaper == "gradient" && current.gradient?.colors == sample.colors) { Wallpaper(background: made.background, photo: nil) } action: { choose(made.background, made.json) }
                }
            } note: { EmptyView() }
            group("Yours") {
                if own { swatch("My gradient", "Gradient", selected: true) { Wallpaper(background: current, photo: nil) } action: { ownGradient = true } }
                if current.wallpaper == "photo", let photo = app.photo {
                    swatch("Photo", "\(Int(photo.size.width)) × \(Int(photo.size.height))", selected: true) { Image(uiImage: photo).resizable().scaledToFill() } action: {}
                }
                swatch("New gradient", "Pick the colours", selected: ownGradient, dashed: true) { Image(systemName: "sparkles").font(.title3).foregroundStyle(.secondary) } action: { ownGradient.toggle() }
                swatch(uploading ? "Uploading" : "Upload a photo", "JPEG, PNG, or HEIC", selected: false, dashed: true) {
                    Image(systemName: "photo.badge.plus").font(.title3).foregroundStyle(.secondary)
                } action: { choosingPhoto = true }
                .disabled(uploading)
            } note: { EmptyView() }
        }
        .photosPicker(isPresented: $choosingPhoto, selection: $photoPicker, matching: .images)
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

    private func group(_ title: String, @ViewBuilder items: () -> some View, @ViewBuilder note: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12, content: items)
            note()
        }
    }

    private func swatch(_ name: String, _ note: String, selected: Bool, dashed: Bool = false, @ViewBuilder preview: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) { SwatchTile(name: name, note: note, selected: selected, dashed: dashed, preview: preview) }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A background as a small swatch of itself, its name, and a note, ringed when chosen; dashed for one still to make.
private struct SwatchTile<Preview: View>: View {
    let name: String
    let note: String
    let selected: Bool
    let dashed: Bool
    @ViewBuilder var preview: Preview

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            Color.clear
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay { preview }
                .background { if dashed { shape.fill(SettingsInk.well.opacity(0.8)) } }
                .clipShape(shape)
                .overlay {
                    if dashed { shape.strokeBorder(Color.primary.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) } else { shape.strokeBorder(Color.primary.opacity(0.1)) }
                }
                .padding(3)
                .overlay { if selected && !dashed { RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(Color.primary, lineWidth: 1.75) } }
                .padding(.bottom, 4)
            Text(name).font(.subheadline.weight(.medium)).lineLimit(1).padding(.leading, 3)
            Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1).padding(.leading, 3)
        }
        .contentShape(Rectangle())
    }
}

/// Pages this screen shows by time of day. A window starts its page and hands back to the first page when it ends.
private struct PageTimes: View {
    @Environment(HomeStore.self) private var store
    @State private var rules = PageSchedule.rules

    private var pages: [DashboardPage] { store.snapshot?.pages ?? [] }

    var body: some View {
        StackedRow(title: "Pages by time of day", meta: pages.count > 1 ? "This screen switches to a page while its time lasts, then back to the first page." : "Add a second dashboard page, such as Night, to switch pages by time.") {
            if pages.count > 1 {
                ForEach($rules) { $rule in
                    HStack(spacing: 8) {
                        SettingsMenu(title: pages.first { $0.id == rule.pageId }?.name ?? "Page") {
                            Picker("Page", selection: $rule.pageId) { ForEach(pages) { Text($0.name).tag($0.id) } }
                        }
                        DatePicker("From", selection: time($rule.from), displayedComponents: .hourAndMinute).labelsHidden()
                        Text("to").font(.subheadline).foregroundStyle(.secondary)
                        DatePicker("Until", selection: time($rule.to), displayedComponents: .hourAndMinute).labelsHidden()
                        Spacer(minLength: 0)
                        Button("Remove this time", systemImage: "xmark") { rules.removeAll { $0.id == rule.id } }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.settings(.ghost, small: true))
                    }
                }
                Button("Add a time") { rules.append(PageRule(pageId: pages[pages.count - 1].id, from: "22:00", to: "07:00")) }
                    .buttonStyle(.settings(small: true))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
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
