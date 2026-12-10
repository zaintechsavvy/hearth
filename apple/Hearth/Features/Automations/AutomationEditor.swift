import SwiftUI

/// One rule written as sentences: when it starts, only if, and then each step, every choice a token in the prose. Unlocking and opening are left to people.
struct AutomationEditor: View {
    @State var rule: Automation
    let location: HomeLocation?
    let sun: SunTimes?
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var saving = false
    @State private var deleting = false

    private var devices: [Device] { (store.snapshot?.devices ?? []).sorted { ($0.room ?? "~", $0.name) < ($1.room ?? "~", $1.name) } }
    private var watchable: [Device] { devices.filter { !["camera", "scene"].contains($0.kind) && !AutomationOptions.matches($0).isEmpty } }
    private var controllable: [Device] { devices.filter { !AutomationOptions.commands($0).isEmpty } }
    private var scenes: [HearthScene] { store.snapshot?.scenes ?? [] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    TextField("Name this automation", text: $rule.name)
                        .font(.title2.weight(.medium))
                        .textInputAutocapitalization(.sentences)
                        .accessibilityIdentifier("automationName")
                        .padding(.horizontal, 4)
                    card {
                        trigger
                        ForEach(rule.conditions.indices, id: \.self) { index in
                            removable({ rule.conditions.remove(at: index) }) { condition(index) }
                        }
                        if rule.conditions.count < 6 { addCondition }
                    }
                    card {
                        ForEach(rule.actions.indices, id: \.self) { index in
                            removable(rule.actions.count > 1 ? { rule.actions.remove(at: index) } : nil) { step(index) }
                        }
                        if rule.actions.count < 12 { addStep }
                    }
                    VStack(alignment: .leading, spacing: Space.xs) {
                        if rule.trigger.type == "sun" {
                            if let location {
                                Label(sunWords(location), systemImage: "mappin.and.ellipse")
                            } else {
                                Label("Set your home's location in Hearth on the web so it knows when the sun rises and sets.", systemImage: "mappin.slash").foregroundStyle(.orange)
                            }
                        }
                        if let status { Label(status, systemImage: "clock.arrow.circlepath") }
                        Text("Unlocking and opening are left to people.")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Space.xxs)
                    if let error { Label(error, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.red).padding(.horizontal, 4) }
                    if !rule.isNew {
                        Button("Delete automation", role: .destructive) { deleting = true }
                            .font(.subheadline)
                            .padding(.horizontal, 4)
                            .padding(.top, 8)
                            .confirmationDialog("Delete \(rule.name)?", isPresented: $deleting, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) { Task { await remove() } }
                            }
                    }
                }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.m)
                .padding(.bottom, Space.xl)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .animation(.smooth, value: rule)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(rule.isNew ? "New automation" : "Edit automation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { Task { await save() } } label: { Text(rule.isNew ? "Create" : "Save") }
                        .disabled(saving || rule.name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("saveAutomation")
                }
            }
        }
        .presentationSizing(.form)
    }

    /// Where the sun times come from, and today's, for a rule that starts on one.
    private func sunWords(_ location: HomeLocation) -> String {
        guard let sun, let rise = ISO8601.parse(sun.sunrise), let set = ISO8601.parse(sun.sunset) else { return location.name }
        return "\(location.name): sunrise \(rise.formatted(date: .omitted, time: .shortened)), sunset \(set.formatted(date: .omitted, time: .shortened))"
    }

    private var status: String? {
        if rule.enabled, let snoozed = rule.snoozedUntil.flatMap(ISO8601.parse), snoozed > Date() {
            return "Snoozed until \(snoozed.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"
        }
        return rule.lastRun.flatMap(ISO8601.parse).map { "Last ran \($0.formatted(.dateTime.weekday(.abbreviated).hour().minute()))" }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.m) { content() }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tiles.radius, style: .continuous).fill(.primary.opacity(0.05)))
    }

    private func removable<Content: View>(_ remove: (() -> Void)?, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            content()
            if let remove {
                Button("Remove", systemImage: "xmark") { Haptics.tick(); remove() }
                    .labelStyle(.iconOnly)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, Token.inset + 4)
            }
        }
        .transition(.opacity)
    }

    private func add<Items: View>(_ title: String, @ViewBuilder items: () -> Items) -> some View {
        Menu { items() } label: { Label(title, systemImage: "plus").font(.subheadline).foregroundStyle(.secondary) }
            .buttonStyle(.plain)
    }

    // MARK: When

    @ViewBuilder private var trigger: some View {
        let days = Binding(get: { rule.trigger.days ?? [] }, set: { rule.trigger.days = $0 })
        switch rule.trigger.type {
        case "time":
            Sentence {
                MenuToken("At", label: "Starts") { kinds }
                TimeToken(label: "Time", text: $rule.trigger.at, fallback: "07:00")
                DaysToken(days: days)
            }
        case "sun":
            let offset = rule.trigger.offset ?? 0
            Sentence {
                MenuToken(Self.offsetWords(offset), label: "Starts") {
                    Picker("When", selection: Binding(get: { offset }, set: { rule.trigger.offset = $0 })) {
                        ForEach(Self.offsets(including: offset), id: \.self) { Text(Self.offsetWords($0)).tag($0) }
                    }
                    Section("Start on something else") { kinds }
                }
                MenuToken(rule.trigger.event ?? "sunset", label: "Sun") {
                    Picker("Sun", selection: Binding(get: { rule.trigger.event ?? "sunset" }, set: { rule.trigger.event = $0 })) {
                        Text("sunrise").tag("sunrise")
                        Text("sunset").tag("sunset")
                    }
                }
                DaysToken(days: days)
            }
        default:
            let device = devices.first { $0.id == rule.trigger.deviceId }
            let held = rule.trigger.forMinutes ?? 0
            Sentence {
                MenuToken("When", label: "Starts") { kinds }
                DeviceToken(devices: watchable, selection: rule.trigger.deviceId, label: "Device") { id in
                    rule.trigger.deviceId = id
                    rule.trigger.match = devices.first { $0.id == id }.flatMap { AutomationOptions.matches($0).first?.match }
                }
                MatchTokens(device: device, match: Binding(get: { rule.trigger.match ?? .init(is: "offline") }, set: { rule.trigger.match = $0 }))
                if rule.trigger.match?.is != "rang" {
                    MenuToken(held == 0 ? "right away" : "for \(held) min", label: "For") {
                        Picker("For", selection: Binding(get: { held }, set: { rule.trigger.forMinutes = $0 })) {
                            ForEach(Array(Set([0, 1, 5, 10, 15, 30, 60, held])).sorted(), id: \.self) { Text($0 == 0 ? "right away" : "for \($0) min").tag($0) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var kinds: some View {
        Picker("Starts", selection: Binding(get: { rule.trigger.type }, set: pickTrigger)) {
            Label("At a time", systemImage: "clock").tag("time")
            Label("At sunrise or sunset", systemImage: "sunset").tag("sun")
            if !watchable.isEmpty { Label("When a device changes", systemImage: "sensor").tag("device") }
        }
    }

    private static func offsets(including value: Int) -> [Int] { Array(Set([-60, -30, -15, 0, 15, 30, 60, value])).sorted() }

    private static func offsetWords(_ offset: Int) -> String {
        guard offset != 0 else { return "At" }
        let amount = abs(offset) % 60 == 0 ? "\(abs(offset) / 60) hr" : "\(abs(offset)) min"
        return "\(amount) \(offset < 0 ? "before" : "after")"
    }

    private func pickTrigger(_ type: String) {
        guard type != rule.trigger.type else { return }
        Haptics.tick()
        switch type {
        case "time": rule.trigger = .time()
        case "sun": rule.trigger = .sun()
        default:
            guard let device = watchable.first, let match = AutomationOptions.matches(device).first else { return }
            rule.trigger = .device(device.id, match.match)
        }
    }

    // MARK: Only if

    @ViewBuilder private func condition(_ index: Int) -> some View {
        let condition = $rule.conditions[index]
        switch condition.wrappedValue.type {
        case "sun":
            Sentence {
                Words("Only")
                MenuToken(condition.wrappedValue.when == "day" ? "in daylight" : "after dark", label: "Only") {
                    Picker("Only", selection: Binding(get: { condition.wrappedValue.when ?? "night" }, set: { condition.wrappedValue.when = $0 })) {
                        Text("after dark").tag("night")
                        Text("in daylight").tag("day")
                    }
                }
            }
        case "time":
            Sentence {
                Words("Only between")
                TimeToken(label: "From", text: condition.after, fallback: "22:00")
                Words("and")
                TimeToken(label: "Until", text: condition.before, fallback: "06:00")
            }
        default:
            let device = devices.first { $0.id == condition.wrappedValue.deviceId }
            Sentence {
                Words("Only if")
                DeviceToken(devices: watchable, selection: condition.wrappedValue.deviceId, label: "Device") { id in
                    condition.wrappedValue.deviceId = id
                    condition.wrappedValue.match = devices.first { $0.id == id }.flatMap { AutomationOptions.matches($0).first { $0.key != "rang" }?.match }
                }
                Words("is")
                MatchTokens(device: device, match: Binding(get: { condition.wrappedValue.match ?? .init(is: "offline") }, set: { condition.wrappedValue.match = $0 }), conditional: true)
            }
        }
    }

    private var addCondition: some View {
        add("Only if") {
            Button("After dark", systemImage: "moon") { rule.conditions.append(Automation.Condition(type: "sun", when: "night")) }
            Button("Between two times", systemImage: "clock") { rule.conditions.append(Automation.Condition(type: "time", after: "22:00", before: "06:00")) }
            if let device = watchable.first, let match = AutomationOptions.matches(device).first(where: { $0.key != "rang" }) {
                Button("A device is in a state", systemImage: "sensor") { rule.conditions.append(Automation.Condition(type: "device", deviceId: device.id, match: match.match)) }
            }
        }
    }

    // MARK: Then

    @ViewBuilder private func step(_ index: Int) -> some View {
        let action = $rule.actions[index]
        let lead = index == 0 ? "Then" : "and"
        switch action.wrappedValue.type {
        case "scene":
            Sentence {
                Words("\(lead) run")
                MenuToken(scenes.first { $0.id == action.wrappedValue.sceneId }?.name ?? "a scene", label: "Scene") {
                    Picker("Scene", selection: Binding(get: { action.wrappedValue.sceneId ?? "" }, set: { action.wrappedValue.sceneId = $0 })) {
                        ForEach(scenes) { Text($0.name).tag($0.id) }
                    }
                }
            }
        case "notify":
            VStack(alignment: .leading, spacing: 8) {
                Sentence {
                    Words("\(lead) send")
                    FieldToken("Alert", text: Binding(get: { action.wrappedValue.title ?? "" }, set: { action.wrappedValue.title = String($0.prefix(80)) }))
                }
                TextField("Add details", text: Binding(get: { action.wrappedValue.body ?? "" }, set: { action.wrappedValue.body = String($0.prefix(200)) }), axis: .vertical)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        default:
            let device = devices.first { $0.id == action.wrappedValue.deviceId }
            let options = device.map(AutomationOptions.commands) ?? []
            let key = AutomationOptions.key(options, action.wrappedValue.command)
            let option = options.first { $0.key == key }
            Sentence {
                Words(lead)
                MenuToken(option?.label.lowercased() ?? "control", label: "Do") {
                    Picker("Do", selection: Binding(get: { key ?? "" }, set: { next in action.wrappedValue.command = options.first { $0.key == next }?.command })) {
                        ForEach(options, id: \.key) { Text($0.label).tag($0.key) }
                    }
                }
                if option?.value != nil { Words("of") }
                DeviceToken(devices: controllable, selection: action.wrappedValue.deviceId, label: "Device") { id in
                    action.wrappedValue.deviceId = id
                    action.wrappedValue.command = devices.first { $0.id == id }.flatMap { AutomationOptions.commands($0).first?.command }
                }
                if let range = option?.value, let command = action.wrappedValue.command {
                    let value = command.amount ?? range.min
                    Words("to")
                    MenuToken("\(AutomationOptions.number(value))\(range.unit)", label: option?.label ?? "Value") {
                        Picker("Value", selection: Binding(get: { value }, set: { action.wrappedValue.command = command.with(amount: $0) })) {
                            ForEach(Self.stops(range, including: value), id: \.self) { Text("\(AutomationOptions.number($0))\(range.unit)").tag($0) }
                        }
                    }
                }
            }
        }
    }

    private static func stops(_ range: AutomationOptions.ValueRange, including value: Double) -> [Double] {
        let stride = range.step * max(1, ((range.max - range.min) / range.step / 20).rounded(.up))
        return Array(Set(Swift.stride(from: range.min, through: range.max, by: stride).map { $0 } + [range.max, value])).sorted()
    }

    private var addStep: some View {
        add("Add a step") {
            if let device = controllable.first, let option = AutomationOptions.commands(device).first {
                Button("Control a device", systemImage: "lightswitch.on") { rule.actions.append(Automation.Action(type: "device", deviceId: device.id, command: option.command)) }
            }
            if let scene = scenes.first {
                Button("Run a scene", systemImage: "theatermasks") { rule.actions.append(Automation.Action(type: "scene", sceneId: scene.id)) }
            }
            Button("Send an alert", systemImage: "bell") { rule.actions.append(Automation.Action(type: "notify", title: rule.name, body: "")) }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            if rule.isNew { try await store.perform("saveAutomation", JSONValue(rule.input)) } else { try await store.perform("saveAutomation", JSONValue(rule.input), .string(rule.id)) }
            Haptics.success()
            dismiss()
        } catch {
            Haptics.error()
            withAnimation { self.error = error.localizedDescription }
        }
    }

    private func remove() async {
        do {
            try await store.perform("deleteAutomation", .string(rule.id))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// The days a rule runs, from a menu of the usual sets and each day on its own; none chosen means every day.
private struct DaysToken: View {
    @Binding var days: [Int]

    var body: some View {
        MenuToken(AutomationOptions.dayWords(days), label: "Days") {
            Button("Every day") { days = [] }
            Button("On weekdays") { days = [1, 2, 3, 4, 5] }
            Button("On weekends") { days = [0, 6] }
            Section {
                ForEach(0..<7, id: \.self) { day in
                    Toggle(Calendar.current.weekdaySymbols[day], isOn: Binding(get: { days.contains(day) }, set: { on in days = on ? (days + [day]).sorted() : days.filter { $0 != day } }))
                }
            }
        }
    }
}

/// A device, picked from a menu grouped by room.
private struct DeviceToken: View {
    let devices: [Device]
    let selection: String?
    let label: String
    let pick: (String) -> Void

    var body: some View {
        let rooms = Dictionary(grouping: devices) { $0.room ?? "Other" }.sorted { $0.key < $1.key }
        MenuToken(devices.first { $0.id == selection }?.name ?? "a device", label: label) {
            ForEach(rooms, id: \.key) { room, members in
                Section(room) {
                    ForEach(members) { device in
                        Button(device.name) { Haptics.tick(); pick(device.id) }
                    }
                }
            }
        }
    }
}

/// What a device does or is, and the number when the state is above or below one.
private struct MatchTokens: View {
    let device: Device?
    @Binding var match: Automation.Match
    var conditional = false

    var body: some View {
        let options = device.map(AutomationOptions.matches)?.filter { !conditional || $0.key != "rang" } ?? []
        let current = options.first { $0.key == match.is }
        MenuToken(current.map { words($0.label) } ?? "changes", label: "State") {
            Picker("State", selection: Binding(get: { match.is }, set: { key in if let option = options.first(where: { $0.key == key }) { match = option.match } })) {
                ForEach(options, id: \.key) { Text(words($0.label)).tag($0.key) }
            }
        }
        if let value = match.value {
            FieldToken("Value", value: Binding(get: { value }, set: { match.value = $0 }))
                .keyboardType(.numbersAndPunctuation)
        }
    }

    private func words(_ label: String) -> String {
        guard conditional else { return label }
        return ["opens": "open", "closes": "closed", "locks": "locked", "unlocks": "unlocked"][label] ?? label.replacingOccurrences(of: "turns ", with: "")
    }
}

extension DeviceCommand {
    /// The number a command carries, for the commands a rule or scene sets with a slider.
    var amount: Double? {
        switch self {
        case .brightness(let value), .fanSpeed(let value), .coverPosition(let value), .targetTemperature(let value): value
        case .temperature(let kelvin): kelvin
        default: nil
        }
    }

    func with(amount value: Double) -> DeviceCommand {
        switch self {
        case .brightness: .brightness(value)
        case .fanSpeed: .fanSpeed(value)
        case .coverPosition: .coverPosition(value)
        case .targetTemperature: .targetTemperature(value)
        case .temperature: .temperature(kelvin: value)
        default: self
        }
    }
}
