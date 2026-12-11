import SwiftUI

/// A device's icon acting out its state, drawn like a symbol at a font size of `size`: a garage door rolls up into its
/// housing, a padlock's shackle lifts and swings, blinds draw up, a door swings on its hinge, a fan's blades turn at its
/// speed and a light glows. Other devices and icons keep their symbol. Under Reduce Motion each change is a crossfade.
struct DeviceIcon: View {
    let device: Device
    let icon: String
    let size: CGFloat
    /// The level a finger is dragging to, shown before the device has it.
    var level: Double?
    /// How far a hold to unlock has got: the shackle lifts with it, before the lock answers.
    var hold: Double = 0
    var glow: Color = .clear
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            ZStack { glyph.id(device.state.text).transition(.opacity) }
                .animation(Motion.fade, value: device.state.text)
        } else {
            glyph
        }
    }

    @ViewBuilder private var glyph: some View {
        let side = size * Glyph.scale
        let line = size * Glyph.weight
        switch device {
        case .lock where icon == "lock":
            PadlockGlyph(unlocked: device.state.active, hold: reduceMotion ? 0 : hold, line: line)
                .frame(width: side, height: side)
        case .cover(let cover) where ["garage", "blinds", "door-closed"].contains(icon):
            Travelling(target: Self.target(cover)) { open in
                switch icon {
                case "garage": GarageShape(open: open, line: line).fill()
                case "blinds": BlindsShape(open: open, line: line).fill()
                default: DoorGlyph(open: open, line: line)
                }
            }
            .frame(width: side, height: side)
        case .binarySensor(let sensor) where icon == "door-closed":
            Travelling(target: sensor.active ? 1 : 0) { DoorGlyph(open: $0, line: line) }
                .frame(width: side, height: side)
        case .fan where icon == "fan":
            let speed = level ?? device.level
            FanGlyph(speed: reduceMotion || speed <= 0 ? 0 : max(0.15, speed / 100), line: line)
                .frame(width: side, height: side)
        case .light:
            let on = level.map { $0 > 0 } ?? device.isOn
            let brightness = device.hasLevel ? (level ?? device.level) / 100 : 1
            symbol
                .background {
                    Circle().fill(glow.mix(with: .white, by: 0.7))
                        .frame(width: side * 1.2, height: side * 1.2)
                        .blur(radius: size * 0.26)
                        .opacity(on ? 0.55 + 0.45 * brightness : 0)
                        .animation(Motion.gentle, value: on ? brightness : -1)
                }
        default:
            symbol
        }
    }

    private var symbol: some View {
        Image(systemName: TileIcons.stateSymbol(device, icon: icon))
            .font(.system(size: size))
            .contentTransition(.symbolEffect(.replace.magic(fallback: .replace)))
    }

    /// Where a cover is headed, from 0 shut to 1 open: its position when it reports one, otherwise the end it is moving to.
    /// Stopped without a position, it stays wherever it had got to.
    private static func target(_ cover: Entity<Cover>) -> Double? {
        cover.position.map { $0 / 100 } ?? ["open": 1, "opening": 1, "closed": 0, "closing": 0][cover.state]
    }
}

/// Proportions shared by the drawn icons: the square they fill and their stroke, both as a fraction of the font size,
/// matching a symbol of regular weight.
enum Glyph {
    static let scale = 1.2
    static let weight = 0.08
}

/// Draws `content` at a cover's travel, eased in and out from wherever it was when its target last changed, over a share of
/// `Motion.travel` as long as the distance. It redraws only while moving.
private struct Travelling<Content: View>: View {
    let target: Double?
    @ViewBuilder let content: (Double) -> Content
    @State private var travel: Travel
    @State private var moving = false

    init(target: Double?, @ViewBuilder content: @escaping (Double) -> Content) {
        self.target = target
        self.content = content
        _travel = State(initialValue: Travel(from: target ?? 0.5, to: target ?? 0.5))
    }

    var body: some View {
        TimelineView(.animation(paused: !moving)) { context in
            content(moving ? travel.value(at: context.date) : travel.to)
        }
        .onChange(of: target) {
            let now = Date()
            let from = travel.value(at: now)
            let to = target ?? from
            travel = Travel(from: from, to: to, start: now, duration: Motion.travel * abs(to - from))
            moving = travel.duration > 0
        }
        .task(id: travel) {
            guard moving else { return }
            try? await Task.sleep(for: .seconds(travel.duration))
            if !Task.isCancelled { moving = false }
        }
    }
}

private struct Travel: Equatable {
    var from: Double
    var to: Double
    var start = Date.distantPast
    var duration = 0.0

    func value(at date: Date) -> Double {
        let t = duration > 0 ? min(1, max(0, date.timeIntervalSince(start) / duration)) : 1
        let eased = t < 0.5 ? 4 * t * t * t : 1 - pow(2 - 2 * t, 3) / 2
        return from + (to - from) * eased
    }
}
