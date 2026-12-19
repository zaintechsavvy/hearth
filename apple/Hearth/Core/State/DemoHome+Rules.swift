import Foundation

/// Automations and scenes in the demo home, made, changed, and run on the device.
extension DemoHome {
    static var rules: DemoArea {
        DemoArea { home, name, args in
            let arg = { (index: Int) -> JSONValue? in args.indices.contains(index) ? args[index] : nil }
            let id = arg(1)?.string ?? arg(0)?.string ?? ""
            switch name {
            case "saveAutomation":
                guard let input = arg(0)?.decode(Automation.Input.self) else { throw APIError(status: 400, message: "That automation is not valid.") }
                try home.checkSafe(input.actions.compactMap { action in action.deviceId.flatMap { id in action.command.map { (id, $0) } } }, "automations")
                let saved = args.count > 1 ? id : UUID().uuidString
                let rule = Automation(id: saved, name: input.name, icon: input.icon, color: input.color, enabled: input.enabled, trigger: input.trigger, conditions: input.conditions, actions: input.actions,
                                      lastRun: home.automations.first { $0.id == saved }?.lastRun)
                if let index = home.automations.firstIndex(where: { $0.id == saved }) { home.automations[index] = rule } else { home.automations.insert(rule, at: 0) }
                return DemoReply(id: saved)
            case "setAutomationEnabled":
                home.updateRule(arg(0)?.string) { $0.enabled = arg(1)?.bool ?? $0.enabled }
            case "snoozeAutomation":
                home.updateRule(arg(0)?.string) { $0.snoozedUntil = arg(1)?.string }
            case "deleteAutomation":
                home.automations.removeAll { $0.id == arg(0)?.string }
            case "runAutomation":
                guard let rule = home.automations.first(where: { $0.id == arg(0)?.string }) else { throw APIError(status: 400, message: "That automation is gone.") }
                for action in rule.actions {
                    if let device = action.deviceId, let command = action.command { home.send(device, command) }
                    if let scene = action.sceneId { _ = home.runScene(scene) }
                }
                home.updateRule(rule.id) { $0.lastRun = ISO8601.string(Date()) }
            case "createScene", "updateScene":
                let creating = name == "createScene"
                guard let input = arg(creating ? 0 : 1)?.decode(SceneInput.self) else { throw APIError(status: 400, message: "That scene is not valid.") }
                try home.checkSafe(input.actions.compactMap { action in Device.isHomeKit(action.deviceId) ? nil : action.command.map { (action.deviceId, $0) } }, "scenes")
                let saved = creating ? UUID().uuidString : id
                let scene = HearthScene(id: saved, name: input.name, icon: input.icon, color: input.color, actions: input.actions)
                var scenes = home.snapshot.scenes
                if let index = scenes.firstIndex(where: { $0.id == saved }) { scenes[index] = scene } else { scenes.append(scene) }
                home.setScenes(scenes)
                return DemoReply(id: saved)
            case "deleteScene":
                home.setScenes(home.snapshot.scenes.filter { $0.id != arg(0)?.string })
            default:
                return nil
            }
            return DemoReply()
        }
    }

    fileprivate func updateRule(_ id: String?, _ change: (inout Automation) -> Void) {
        guard let index = automations.firstIndex(where: { $0.id == id }) else { return }
        change(&automations[index])
    }

    fileprivate func checkSafe(_ commands: [(String, DeviceCommand)], _ what: String) throws {
        for (id, command) in commands {
            guard let device = snapshot.device(id) else { throw APIError(status: 400, message: "One of those devices is not connected.") }
            if device.isSensitive(command) { throw APIError(status: 400, message: "For safety, \(what) cannot unlock or open \(device.name).") }
        }
    }

    static func sampleSun(_ now: Date = Date()) -> SunTimes {
        let day = Calendar.current.startOfDay(for: now)
        return SunTimes(sunrise: ISO8601.string(day.addingTimeInterval(7 * 3600 + 34 * 60)), sunset: ISO8601.string(day.addingTimeInterval(16 * 3600 + 43 * 60)))
    }

    static func sampleAutomations(_ now: Date) -> [Automation] {
        [
            Automation(id: "porch", name: "Porch light at sunset", enabled: true, trigger: .sun(), actions: [Automation.Action(type: "device", deviceId: "demo:porch", command: .power(true))],
                       lastRun: ISO8601.string(now.addingTimeInterval(-20 * 3600))),
            Automation(id: "morning", name: "Good morning", enabled: true, trigger: .time("07:00", days: [1, 2, 3, 4, 5]),
                       actions: [Automation.Action(type: "device", deviceId: "demo:kitchen-pendants", command: .power(true)), Automation.Action(type: "device", deviceId: "demo:thermostat", command: .thermostatMode("heat"))],
                       lastRun: ISO8601.string(now.addingTimeInterval(-9 * 3600))),
            Automation(id: "welcome", name: "Welcome home after dark", enabled: true, trigger: .device("demo:front-lock", .init(is: "unlocked")),
                       conditions: [Automation.Condition(type: "sun", when: "night")], actions: [Automation.Action(type: "device", deviceId: "demo:living-lamp", command: .brightness(60))]),
            Automation(id: "garage", name: "Garage left open", enabled: false, trigger: .device("demo:garage", .init(is: "open"), forMinutes: 10),
                       actions: [Automation.Action(type: "notify", title: "Garage door was left open", body: "Hearth is closing it."), Automation.Action(type: "device", deviceId: "demo:garage", command: .cover("close"))]),
            Automation(id: "bedtime", name: "Lights out at bedtime", enabled: true, trigger: .time("23:00"),
                       actions: [Automation.Action(type: "scene", sceneId: "good-night")], snoozedUntil: ISO8601.string(now.addingTimeInterval(3 * 3600))),
        ]
    }
}
