import SwiftUI
import UIKit

/// A full-screen moment: a light, fan, lock, door, garage, or window changed somewhere else, a leak, or the doorbell.
struct WallMoment: Identifiable, Equatable {
    enum Kind: String, Equatable { case light, fan, lock, garage, door, window, leak, doorbell }

    let id = UUID()
    var kind: Kind
    /// On, open, or unlocked: the change that the scene plays forwards.
    var on: Bool
    var title: String
    var detail: String
    var tint: Color?
    /// Seconds it holds the screen; a leak stays until someone taps it.
    var hold: Double?
}

/// The clock the wall reads, shifted by the `-wallTime HH:mm` launch argument so screenshots can show any hour.
enum WallClock {
    static let offset: TimeInterval = {
        guard let text = UserDefaults.standard.string(forKey: "wallTime") else { return 0 }
        let start = Calendar.current.startOfDay(for: Date())
        return start.addingTimeInterval(Double(WallSettings.minutes(text)) * 60).timeIntervalSinceNow
    }()

    static var now: Date { Date().addingTimeInterval(offset) }
    static func shifted(_ date: Date) -> Date { date.addingTimeInterval(offset) }
}

/// Wall tablet mode on this device: keeps the display on, rests after the idle delay with the backlight dimmed, wakes on
/// a touch, a change on a device ticked under Wake on, or someone walking up, and plays moments for changes made elsewhere.
@MainActor
@Observable
final class WallController {
    enum Simulation: String, CaseIterable, Identifiable {
        case motion, doorbell, garage, light
        var id: String { rawValue }
    }

    private static let fresh: TimeInterval = 60
    /// A change this soon after a touch on this screen was made here, so it plays on its tile instead of as a moment.
    private static let touchedHere: TimeInterval = 3

    var settings: WallSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            update()
        }
    }
    private(set) var resting = false
    private(set) var night = false
    private(set) var moments: [WallMoment] = []

    @ObservationIgnored weak var store: HomeStore?
    @ObservationIgnored private var active = true
    @ObservationIgnored private var backgrounded = false
    @ObservationIgnored private var lastActive = Date()
    @ObservationIgnored private var lastTouch = Date.distantPast
    @ObservationIgnored private var seen: [String: String]?
    @ObservationIgnored private var savedBrightness: CGFloat?
    @ObservationIgnored private var dimmedTo: CGFloat?
    @ObservationIgnored private var rearmed = false
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var holding: Task<Void, Never>?
    @ObservationIgnored private var ramp: Task<Void, Never>?
    @ObservationIgnored private let forcedNight: Bool? = UserDefaults.standard.object(forKey: "wallNight").map { _ in UserDefaults.standard.bool(forKey: "wallNight") }
    @ObservationIgnored private let approach = ApproachDetector()

    init() {
        settings = WallSettings.load()
        approach.onPerson = { [weak self] in self?.wake() }
        resting = settings.enabled && UserDefaults.standard.bool(forKey: "wallRest")
        if let kind = UserDefaults.standard.string(forKey: "wallMoment").flatMap(WallMoment.Kind.init) { show(Self.sample(kind, on: UserDefaults.standard.object(forKey: "wallMomentOff") == nil)) }
        tick()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.tick()
            }
        }
    }

    // MARK: Resting and waking

    func touched() {
        lastTouch = Date()
        lastActive = lastTouch
        update()
    }

    func wake() {
        lastActive = Date()
        guard resting else { return update() }
        withAnimation(WallMotion.wake) { resting = false }
        update()
    }

    func rest() {
        guard settings.enabled else { return }
        withAnimation(WallMotion.rest) { resting = true }
        update()
    }

    func leave() {
        withAnimation(WallMotion.wake) { settings.enabled = false }
    }

    /// Coming back from the background wakes the screen, as a tablet's own display waking does; a pulled-down Control Centre does not.
    func setPhase(_ phase: ScenePhase) {
        if phase == .background { backgrounded = true }
        active = phase == .active
        if active && backgrounded {
            backgrounded = false
            lastActive = Date()
            resting = false
        }
        update()
    }

    private func tick() {
        let next = forcedNight ?? settings.isNight(WallClock.now)
        if next != night { withAnimation(WallMotion.night) { night = next } }
        if settings.enabled, active, !resting, settings.idleMinutes > 0, Date().timeIntervalSince(lastActive) >= settings.idleMinutes * 60 { rest() }
        else { update() }
    }

    private func update() {
        let on = settings.enabled && active
        if !on, resting { resting = false }
        let awake = switch settings.keepAwake {
        case .always: true
        case .inUse: Date().timeIntervalSince(lastActive) < settings.awakeMinutes * 60
        case .never: false
        }
        let hold = on && awake
        let entering = on && resting && !rearmed
        rearmed = on && resting
        if entering && !hold {
            UIApplication.shared.isIdleTimerDisabled = true
            UIApplication.shared.isIdleTimerDisabled = false
        } else if UIApplication.shared.isIdleTimerDisabled != hold {
            UIApplication.shared.isIdleTimerDisabled = hold
        }
        CameraFeed.resting = on && resting
        if on && resting { dim() } else { restoreBrightness() }
        if on && resting && settings.wakeOnApproach { approach.start() } else { approach.stop() }
    }

    // MARK: Brightness

    private var screen: UIScreen? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first }

    private func dim() {
        guard let screen else { return }
        let entering = savedBrightness == nil
        let saved = savedBrightness ?? screen.brightness
        savedBrightness = saved
        let target = saved * CGFloat(night ? max(0.12, 1 - settings.dimLevel * 2) : max(0.35, settings.clockBrightness))
        guard target != dimmedTo else { return }
        dimmedTo = target
        ramp?.cancel()
        guard abs(screen.brightness - target) > 0.01 else { return }
        ease(screen, to: target, over: 1.6, after: entering ? WallMotion.settled : 0)
    }

    private func restoreBrightness() {
        guard let saved = savedBrightness, let screen else { return }
        savedBrightness = nil
        dimmedTo = nil
        ramp?.cancel()
        ease(screen, to: saved, over: 0.6)
    }

    /// Moves the backlight along an ease-in-out curve, since `UIScreen.brightness` has no animation of its own. Each step
    /// blocks the main thread, so a ramp that would overlap the resting fade waits until the clock is up.
    private func ease(_ screen: UIScreen, to target: CGFloat, over seconds: Double, after delay: Double = 0) {
        ramp = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            let start = screen.brightness
            let steps = max(1, Int(seconds * 30))
            for step in 1...steps {
                try? await Task.sleep(for: .seconds(seconds / Double(steps)))
                guard !Task.isCancelled else { return }
                let t = Double(step) / Double(steps)
                screen.brightness = start + (target - start) * CGFloat(t * t * (3 - 2 * t))
            }
            self?.ramp = nil
        }
    }

    // MARK: Changes at home

    /// Compares each device with how it was last seen: a change on a device ticked under Wake on, or a leak, wakes the
    /// screen, and a change made elsewhere plays its moment.
    func observe(_ devices: [Device]) {
        guard settings.enabled else { seen = nil; return }
        let known = seen
        var next: [String: String] = [:]
        let elsewhere = Date().timeIntervalSince(lastTouch) > Self.touchedHere
        let chosen = settings.waking(devices)
        for device in devices where device.available {
            guard let state = Self.state(device) else { continue }
            next[device.id] = state
            guard let before = known?[device.id], before != state else { continue }
            react(device, wakes: settings.wakes(device, from: before, to: state, chosen: chosen), elsewhere: elsewhere)
        }
        seen = next
    }

    private func react(_ device: Device, wakes: Bool, elsewhere: Bool) {
        switch device {
        case .event(let event):
            guard wakes, let last = event.last.flatMap(ISO8601.parse), Date().timeIntervalSince(last) < Self.fresh else { return }
            wake()
            show(WallMoment(kind: .doorbell, on: true, title: "Someone is at the door", detail: device.name, hold: 8))
        default:
            let moment = Self.moment(device)
            if wakes || moment?.kind == .leak { wake() }
            guard let moment else { return }
            if moment.kind == .leak || (elsewhere && allowed(device.id)) { show(moment) }
        }
    }

    private func allowed(_ id: String) -> Bool {
        if settings.moments == .off || (resting && !settings.momentsResting) { return false }
        return settings.moments == .all || settings.momentDevices.contains(id)
    }

    private func show(_ moment: WallMoment) {
        if moment.kind == .leak { moments.removeAll { $0.kind != .leak } }
        moments = Array((moments + [moment]).suffix(6))
        if moments.count == 1 { hold() }
    }

    func dismissMoments() {
        holding?.cancel()
        withAnimation(WallMotion.moment) { moments = [] }
    }

    private func hold() {
        holding?.cancel()
        guard let first = moments.first, let seconds = first.hold else { return }
        holding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            withAnimation(WallMotion.moment) { _ = self.moments.removeFirst() }
            self.hold()
        }
    }

    // MARK: Demo

    /// Rests the screen, then a few seconds later plays what a motion sensor, a ring, or a change elsewhere would, waking
    /// it only if that device is ticked under Wake on.
    func simulate(_ what: Simulation) {
        rest()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard let self, let store, let devices = store.snapshot?.devices else { return }
            switch what {
            case .motion, .doorbell:
                let group: WakeGroup = what == .motion ? .presence : .doorbells
                guard let device = devices.first(where: { WakeGroup($0) == group }), settings.waking(devices).contains(device.id) else { return }
                wake()
                if what == .doorbell { show(WallMoment(kind: .doorbell, on: true, title: "Someone is at the door", detail: device.name, hold: 8)) }
            case .garage, .light:
                let device = devices.first { what == .garage ? Self.moment($0)?.kind == .garage : $0.kind == "light" && !$0.isOn }
                guard let device else { return }
                lastTouch = .distantPast
                let command: DeviceCommand = what == .light ? .power(true) : .cover(Self.state(device) == "on" ? "close" : "open")
                try? await store.send(device, command)
            }
        }
    }

    // MARK: Reading devices

    private static func opening(_ sensorClass: String) -> Bool { ["door", "window", "garage", "opening"].contains(sensorClass) }

    private static func state(_ device: Device) -> String? {
        switch device {
        case .light, .fan: device.isOn ? "on" : "off"
        case .lock(let lock): lock.state == "locked" ? "off" : lock.state == "unlocked" || lock.state == "open" ? "on" : nil
        case .cover(let cover) where ["garage", "gate", "door"].contains(cover.coverClass): cover.state == "open" ? "on" : cover.state == "closed" ? "off" : nil
        case .binarySensor(let sensor): sensor.active ? "on" : "off"
        case .event(let event) where event.eventClass == "doorbell": event.last ?? ""
        default: nil
        }
    }

    private static func moment(_ device: Device) -> WallMoment? {
        let on = state(device) == "on"
        let room = device.room.flatMap { device.name.localizedCaseInsensitiveContains($0) ? nil : $0 }
        let place = [room, "just now"].compactMap(\.self).joined(separator: " · ")
        switch device {
        case .light(let light):
            return WallMoment(kind: .light, on: on, title: device.name, detail: [on ? "Turned on" : "Turned off", room].compactMap(\.self).joined(separator: " · "),
                              tint: light.colorMode == "color" ? Color.light(light.color) : nil, hold: 3.2)
        case .fan:
            return WallMoment(kind: .fan, on: on, title: device.name, detail: [on ? "Turned on" : "Turned off", room].compactMap(\.self).joined(separator: " · "), hold: 3.2)
        case .lock:
            return WallMoment(kind: .lock, on: on, title: "\(device.name) \(on ? "unlocked" : "locked")", detail: place, hold: 5)
        case .cover(let cover):
            return WallMoment(kind: cover.coverClass == "garage" ? .garage : .door, on: on, title: "\(device.name) \(on ? "opened" : "closed")", detail: place, hold: 5)
        case .binarySensor(let sensor) where sensor.sensorClass == "leak":
            return WallMoment(kind: .leak, on: on, title: on ? "Water leak" : "\(device.name) is dry again", detail: on ? "\([device.name, device.room].compactMap(\.self).joined(separator: " · ")). Check it now, then tap to close." : place, hold: on ? nil : 5)
        case .binarySensor(let sensor) where opening(sensor.sensorClass):
            let kind: WallMoment.Kind = sensor.sensorClass == "garage" ? .garage : sensor.sensorClass == "window" ? .window : .door
            return WallMoment(kind: kind, on: on, title: "\(device.name) \(on ? "opened" : "closed")", detail: place, hold: 5)
        default:
            return nil
        }
    }

    private static func sample(_ kind: WallMoment.Kind, on: Bool) -> WallMoment {
        let titles: [WallMoment.Kind: (String, String)] = [
            .light: ("Pendants", on ? "Turned on · Kitchen" : "Turned off · Kitchen"), .fan: ("Ceiling fan", on ? "Turned on · Bedroom" : "Turned off · Bedroom"),
            .lock: ("Front door \(on ? "unlocked" : "locked")", "Entry · just now"), .garage: ("Garage door \(on ? "opened" : "closed")", "Garage · just now"),
            .door: ("Back door \(on ? "opened" : "closed")", "Kitchen · just now"), .window: ("Bedroom window \(on ? "opened" : "closed")", "Bedroom · just now"),
            .leak: ("Water leak", "Under the sink · Kitchen. Check it now, then tap to close."), .doorbell: ("Someone is at the door", "Front door"),
        ]
        let (title, detail) = titles[kind]!
        return WallMoment(kind: kind, on: on, title: title, detail: detail, hold: 600)
    }
}
