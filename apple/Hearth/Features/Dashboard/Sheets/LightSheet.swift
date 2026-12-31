import SwiftUI

/// Brightness, colour, and white temperature for one light, laid out as the web's light controls: its state and
/// power on one row, brightness under it, then colour or white, all in view as the sheet opens.
struct LightDetail: View {
    let light: Entity<Light>
    @Environment(HomeStore.self) private var store
    @State private var mode = "color"
    @State private var picked = Color.orange
    @State private var kelvin = 2700.0
    @State private var level = 100.0
    @State private var sliding = false
    @State private var pending: Task<Void, Never>?
    @State private var error: String?

    private static let presets = [("Candle", "#ff9a3c"), ("Sunset", "#ff6a3d"), ("Rose", "#ff4f7b"), ("Magenta", "#e64fd0"), ("Violet", "#8b5cf6"), ("Ocean", "#3b82f6"),
                                  ("Sky", "#38bdf8"), ("Teal", "#14b8a6"), ("Lime", "#84cc16"), ("Forest", "#22c55e"), ("Gold", "#facc15"), ("Red", "#ef4444")]
    private static let whites: [(String, Double)] = [("Warm", 2700), ("Soft", 3000), ("Neutral", 4000), ("Daylight", 5500), ("Cool", 6500)]

    private var device: Device { .light(light) }
    private var both: Bool { light.supportsColor && light.temperatureRange != nil }
    private var tint: Color { light.colorMode == "color" ? Color.light(light.color) ?? .tile("amber") : light.temperature.map(LightColor.kelvin) ?? .tile("amber") }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                TileBadge(symbol: TileIcons.symbol(TileIcons.defaultStyle(device).icon), tone: light.on ? .on : .rest, tint: tint, size: 44)
                    .symbolVariant(light.on ? .fill : .none)
                Text(light.on ? "On" : "Off")
                    .font(.title3.weight(.semibold))
                    .contentTransition(.interpolate)
                Spacer(minLength: 8)
                Toggle("Power", isOn: Binding(get: { light.on }, set: { on in send(.power(on)) }))
                    .fixedSize()
            }
            if light.dimmable {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Brightness").font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Int(level))%").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Slider(value: $level, in: 1...100, step: 1) { editing in
                        sliding = editing
                        if !editing { send(.brightness(level)) }
                    }
                    .tint(tint)
                    .accessibilityLabel("\(light.name) brightness")
                }
            }
            if both {
                Picker("Light", selection: $mode) {
                    Text("Colour").tag("color")
                    Text("White").tag("white")
                }
                .pickerStyle(.segmented)
            }
            if light.supportsColor, mode == "color" || !both { colours }
            if let range = light.temperatureRange, mode == "white" || !light.supportsColor { whites(range) }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .onAppear {
            mode = light.colorMode ?? (light.supportsColor ? "color" : "white")
            picked = Color.light(light.color) ?? Color(hex: "#ff9a3c")
            kelvin = light.temperature ?? light.temperatureRange.map { min($0.max, max($0.min, 2700)) } ?? 2700
            level = max(1, light.brightness)
        }
        .animation(Motion.snappy, value: mode)
        .animation(Motion.fade, value: light.on)
        .onChange(of: light.brightness) { _, next in if !sliding { level = max(1, next) } }
    }

    private static let swatchDiameter: CGFloat = 40
    // The outer swatches and the native picker all use the same 44-point cell.
    // Flexible gaps go between cells, so the first and last centres stay fixed.
    private var colours: some View {
        VStack(spacing: 8) {
            ForEach(0..<(Self.presets.count / 6), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { column in
                        if column > 0 { Spacer(minLength: 0) }
                        let (name, hex) = Self.presets[row * 6 + column]
                        swatch(name, hex: hex)
                    }
                }
            }
            HStack {
                Text("Any colour")
                    .padding(.leading, 2) // The 40-point disc starts 2 points into its cell.
                    .accessibilityHidden(true)
                Spacer(minLength: 8)
                ColorPicker("Any colour", selection: $picked, supportsOpacity: false)
                    .labelsHidden()
                    // The iOS colour well has a 28-point intrinsic diameter. Scale inside the fixed column.
                    .scaleEffect(Self.swatchDiameter / 28)
                    .frame(width: 44, height: 44)
                    .accessibilityIdentifier("light-custom-colour")
                    .onChange(of: picked) { _, next in
                        let color = LightColor.hs(next.hex)
                        later(.color(hue: color.hue, saturation: color.saturation))
                    }
            }
        }
        .padding(.horizontal, 8)
    }

    private func swatch(_ name: String, hex: String) -> some View {
        let color = LightColor.hs(hex)
        let selected = light.colorMode == "color" && abs((light.color?.hue ?? -99) - color.hue) < 6 && abs((light.color?.saturation ?? -99) - color.saturation) < 8
        return Button {
            Haptics.tick()
            send(.color(hue: color.hue, saturation: color.saturation))
        } label: {
            Circle().fill(Color(hex: hex))
                .frame(width: Self.swatchDiameter, height: Self.swatchDiameter)
                .overlay(Circle().strokeBorder(Color.primary.opacity(selected ? 0.85 : 0.1), lineWidth: selected ? 2.5 : 1))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func whites(_ range: KelvinRange) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(Self.whites.filter { $0.1 >= range.min - 200 && $0.1 <= range.max + 200 }, id: \.0) { name, value in
                    let clamped = min(range.max, max(range.min, value))
                    let selected = light.colorMode == "white" && abs((light.temperature ?? 0) - clamped) < 100
                    Button {
                        Haptics.tick()
                        kelvin = clamped
                        send(.temperature(kelvin: clamped))
                    } label: {
                        VStack(spacing: 6) {
                            Circle().fill(LightColor.kelvin(clamped)).frame(width: 32, height: 32)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(selected ? 0.85 : 0.1), lineWidth: selected ? 2.5 : 1))
                            Text(name).font(.caption2).foregroundStyle(selected ? .primary : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            VStack(spacing: 4) {
                Slider(value: $kelvin, in: range.min...range.max, step: 50) { editing in if !editing { send(.temperature(kelvin: kelvin)) } }
                    .tint(LightColor.kelvin(kelvin))
                    .background(Capsule().fill(LinearGradient(colors: [LightColor.kelvin(range.min), LightColor.kelvin(range.max)], startPoint: .leading, endPoint: .trailing)).frame(height: 4))
                Text(verbatim: "\(Int(kelvin)) K").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    /// The colour wheel moves continuously, so only where it settles is sent.
    private func later(_ command: DeviceCommand) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            send(command)
        }
    }

    private func send(_ command: DeviceCommand) {
        Task {
            do { try await store.send(device, command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

enum LightColor {
    /// Hue in degrees and saturation from 0 to 100, from `#rrggbb`, as the web's `hexToHs`.
    static func hs(_ hex: String) -> HueSaturation {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        let r = Double((value >> 16) & 0xff) / 255, g = Double((value >> 8) & 0xff) / 255, b = Double(value & 0xff) / 255
        let high = max(r, g, b), delta = high - min(r, g, b)
        var hue = 0.0
        if delta > 0 { hue = high == r ? 60 * ((g - b) / delta).truncatingRemainder(dividingBy: 6) : high == g ? 60 * ((b - r) / delta + 2) : 60 * ((r - g) / delta + 4) }
        return HueSaturation(hue: ((hue + 360).truncatingRemainder(dividingBy: 360)).rounded(), saturation: high == 0 ? 0 : (delta / high * 100).rounded())
    }

    /// The colour of white light at a temperature, by Tanner Helland's fit to blackbody colours.
    static func kelvin(_ kelvin: Double) -> Color {
        let t = kelvin / 100
        let red = t <= 66 ? 255 : 329.698727446 * pow(t - 60, -0.1332047592)
        let green = t <= 66 ? 99.4708025861 * log(t) - 161.1195681661 : 288.1221695283 * pow(t - 60, -0.0755148492)
        let blue = t >= 66 ? 255 : t <= 19 ? 0 : 138.5177312231 * log(t - 10) - 305.0447927307
        let unit = { (value: Double) in min(255, max(0, value)) / 255 }
        return Color(.sRGB, red: unit(red), green: unit(green), blue: unit(blue))
    }
}

/// Blinds and shades: their position, and open, stop, and close. Garage doors, doors, and gates keep the confirmed open.
struct CoverControls: View {
    let cover: Entity<Cover>
    @Environment(HomeStore.self) private var store
    @State private var error: String?

    private var device: Device { .cover(cover) }

    var body: some View {
        if ["garage", "door", "gate"].contains(cover.coverClass) {
            VStack(spacing: 16) {
                StateControls(device: device)
                if cover.canStop, ["opening", "closing"].contains(cover.state) {
                    Button("Stop", systemImage: "stop.fill") { send(.cover("stop")) }.buttonStyle(.glass).controlSize(.large)
                }
            }
        } else {
            VStack(spacing: 22) {
                if cover.canSetPosition {
                    VerticalSlider(value: cover.position ?? (cover.state == "closed" ? 0 : 100), tint: .tile("graphite"), label: "\(cover.name) position", lit: false) { value in
                        send(.coverPosition(value))
                    }
                }
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Button("Open", systemImage: "chevron.up") { send(.cover("open")) }
                        if cover.canStop { Button("Stop", systemImage: "stop.fill") { send(.cover("stop")) } }
                        Button("Close", systemImage: "chevron.down") { send(.cover("close")) }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
    }

    private func send(_ command: DeviceCommand) {
        Haptics.tap()
        Task {
            do { try await store.send(device, command); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}
