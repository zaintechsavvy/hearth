import SwiftUI

/// The alarm: its state at a glance (rose while disarmed, green while armed, red when triggered), the next thing to do, and disarming behind the
/// alarm's own code or the household's confirm.
struct AlarmTile: View {
    let tile: Tile
    let alarm: Entity<Alarm>
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var error: String?
    @State private var hold = HoldState()

    private var armed: Bool { alarm.state != "disarmed" }
    private var triggered: Bool { alarm.state == "triggered" }
    /// Disarming opens the home, so without a code of its own it takes a hold, unless the household uses the PIN.
    private var holdsToDisarm: Bool { armed && alarm.available && alarm.codeFormat == nil && store.snapshot?.openMethod != "pin" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AlarmBadge(alarm: alarm)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tile.label ?? alarm.name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(error ?? Device.alarm(alarm).state.text)
                        .font(.caption.weight(armed ? .regular : .medium))
                        .foregroundStyle(error != nil || !armed ? Color.activityDanger : triggered ? Color.white.opacity(0.85) : .secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if tile.size.rows == 1, holdsToDisarm {
                    disarm(RoundedRectangle(cornerRadius: 12, style: .continuous), fill: .gray.opacity(0.1), ink: .primary, inset: 16, height: 36)
                } else if tile.size.rows == 1 {
                    Button(armed ? "Disarm" : "Arm") { next() }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(armed ? Color.primary : Color.activityDanger)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background((armed ? Color.gray.opacity(0.1) : Color.activityDanger.opacity(0.12)), in: .rect(cornerRadius: 12))
                        .buttonStyle(.plain)
                }
            }
            if tile.size.rows == 2 {
                Spacer(minLength: 0)
                if holdsToDisarm {
                    disarm(Capsule(), fill: .primary, ink: Color(uiColor: .systemBackground), inset: 12, height: 34, symbol: true)
                } else if armed {
                    ChoiceChip(label: "Disarm", symbol: "shield.slash", selected: true) { open(tile.id) }
                } else {
                    FlowLayout(spacing: 8) {
                        ForEach(alarm.modes, id: \.self) { mode in
                            ChoiceChip(label: AlarmModes.label(mode), symbol: AlarmModes.symbol(mode)) { arm(mode) }
                        }
                    }
                }
            } else if tile.size.rows >= 3 {
                AlarmKeypad(alarm: alarm, inTile: true)
                if !armed, !alarm.codeToArm {
                    Spacer(minLength: 0)
                    Text(Device.alarm(alarm).state.text).font(.title.weight(.medium))
                    Text("Pick a mode to arm it").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(triggered ? Color.white : .primary)
        .padding(tile.size.rows == 1 ? 0 : 16)
        .padding(.horizontal, tile.size.rows == 1 ? 14 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: tile.size.rows == 1 ? .leading : .topLeading)
        .background { if triggered { LinearGradient(colors: [LeakTile.alert.mix(with: .white, by: 0.12), LeakTile.alert], startPoint: .top, endPoint: .bottom) } }
        .tileSurface(.rest)
        .opacity(alarm.available ? 1 : 0.55)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .accessibilityElement(children: .contain)
        .animation(HoldToAct.calm, value: alarm.state)
    }

    /// The tile's Disarm, held to disarm in place.
    private func disarm(_ shape: some Shape, fill: Color, ink: Color, inset: CGFloat, height: CGFloat, symbol: Bool = false) -> some View {
        HStack(spacing: 6) {
            if symbol, !hold.done, !hold.hint { Image(systemName: "shield.slash").transition(.opacity) }
            HoldLabel(word: "Disarm", state: hold)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(ink)
        .padding(.horizontal, inset)
        .frame(height: height)
        .background { HoldFill(state: hold, shape: shape, color: ink.opacity(0.25)) }
        .background(shape.fill(fill))
        .contentShape(shape)
        .onTapGesture { withAnimation(HoldToAct.calm) { hold.tapped() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Disarm \(alarm.name)")
        .accessibilityValue(hold.hint ? "Hold to disarm" : "")
        .accessibilityHint("Touch and hold to disarm.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { hold.tapped() }
        .holdToAct("Disarm", alarm.name, state: $hold) { Task { await disarmNow() } }
    }

    private func disarmNow() async {
        do { try await store.send(.alarm(alarm), .alarm(action: "disarm", mode: nil, code: nil)); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
    }

    private func next() {
        if armed || alarm.codeToArm || alarm.modes.count != 1 { open(tile.id) } else { arm(alarm.modes[0]) }
    }

    private func arm(_ mode: String) {
        guard !alarm.codeToArm else { return open(tile.id) }
        Haptics.tap()
        Task {
            do { try await store.send(.alarm(alarm), .alarm(action: "arm", mode: mode, code: nil)); error = nil } catch { Haptics.error(); self.error = error.localizedDescription }
        }
    }
}

enum AlarmModes {
    static func label(_ mode: String) -> String { ["home": "Home", "away": "Away", "night": "Night", "vacation": "Vacation"][mode] ?? mode.capitalized }
    static func symbol(_ mode: String) -> String { ["home": "house", "away": "sun.max", "night": "moon", "vacation": "airplane"][mode] ?? "shield" }
}

struct AlarmBadge: View {
    let alarm: Entity<Alarm>
    var size: CGFloat = 40

    var body: some View {
        let armed = alarm.state != "disarmed", triggered = alarm.state == "triggered"
        let tint = triggered ? Color.white : armed ? Color.tile("green") : Color.activityDanger
        Image(systemName: triggered ? "light.beacon.max.fill" : armed ? "checkmark.shield" : "shield.slash")
            .font(.system(size: size * 0.46))
            .foregroundStyle(tint)
            .symbolEffect(.pulse, options: .repeat(.continuous), isActive: triggered)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background(Circle().fill(tint.opacity(0.15)))
    }
}

/// Disarm with the alarm's code or the household PIN, or arm by mode. In a tile every code goes through the keypad; in the sheet the household
/// PIN uses the shared PIN entry.
struct AlarmKeypad: View {
    let alarm: Entity<Alarm>
    var inTile = false
    var onDone: () -> Void = {}
    @Environment(HomeStore.self) private var store
    @State private var mode: String?
    @State private var error: String?

    private var armed: Bool { alarm.state != "disarmed" }
    private var chosen: String { mode ?? alarm.modes.first ?? "away" }

    var body: some View {
        VStack(spacing: 14) {
            if !armed {
                FlowLayout(spacing: 8) {
                    ForEach(alarm.modes, id: \.self) { item in
                        ChoiceChip(label: AlarmModes.label(item), symbol: AlarmModes.symbol(item), selected: alarm.codeToArm && chosen == item) {
                            if alarm.codeToArm { mode = item } else { Task { try? await send(.alarm(action: "arm", mode: item, code: nil)) } }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: inTile ? .leading : .center)
                if alarm.codeToArm {
                    CodePad(label: "Alarm code", submitLabel: "Arm", text: alarm.codeFormat == "text") { try await send(.alarm(action: "arm", mode: chosen, code: $0)) }
                }
            } else if alarm.codeFormat != nil {
                CodePad(label: "Alarm code", submitLabel: "Disarm", text: alarm.codeFormat == "text") { try await send(.alarm(action: "disarm", mode: nil, code: $0)) }
            } else if store.snapshot?.openMethod == "pin" {
                if inTile {
                    CodePad(label: "Household PIN", submitLabel: "Disarm", length: store.snapshot?.pinLength) { try await send(.alarm(action: "disarm", mode: nil, code: nil), pin: $0) }
                } else {
                    PinEntry(verb: "Disarm") { try await send(.alarm(action: "disarm", mode: nil, code: nil), pin: $0) }
                }
            } else {
                HoldButton(verb: "Disarm", name: alarm.name) { Task { try? await send(.alarm(action: "disarm", mode: nil, code: nil)) } }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
    }

    private func send(_ command: DeviceCommand, pin: String? = nil) async throws {
        do {
            try await store.send(.alarm(alarm), command, pin: pin)
            error = nil
            onDone()
        } catch {
            Haptics.error()
            if pin == nil, case .alarm(_, _, nil) = command { self.error = error.localizedDescription }
            throw error
        }
    }
}

struct AlarmControls: View {
    let alarm: Entity<Alarm>

    var body: some View {
        let armed = alarm.state != "disarmed"
        VStack(spacing: 20) {
            AlarmBadge(alarm: alarm, size: 110)
                .frame(width: 150, height: 150)
                .glassEffect(.regular, in: .circle)
                .padding(.top, 12)
            Text(Device.alarm(alarm).state.text).font(.largeTitle.weight(.medium))
            Text(armed
                 ? alarm.codeFormat != nil ? "Enter the alarm's code to disarm it." : "Disarming is confirmed the way your home opens."
                 : "Pick how it should guard the home.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            AlarmKeypad(alarm: alarm).frame(maxWidth: 340)
        }
        .frame(maxWidth: .infinity)
    }
}
