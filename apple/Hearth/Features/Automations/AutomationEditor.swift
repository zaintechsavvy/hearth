import SwiftUI

/// One rule as a sheet of plain rows: its name and what it does in a sentence, then When, Only if and Then, each part a
/// native picker. Unlocking and opening are left to people.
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
            Form {
                Section {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        TextField("Name", text: $rule.name)
                            .font(.title2.weight(.semibold))
                            .textInputAutocapitalization(.sentences)
                            .accessibilityIdentifier("automationName")
                        Text(AutomationOptions.summary(rule, devices: devices, scenes: scenes))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                            .accessibilityIdentifier("automationSummary")
                    }
                    .padding(.vertical, Space.xs)
                }
                Section {
                    trigger
                } header: {
                    PartHeader("When")
                } footer: {
                    if rule.trigger.type == "sun" { Text(sunWords) }
                }
                ForEach(rule.conditions.indices, id: \.self) { index in
                    Section {
                        condition(index)
                    } header: {
                        PartHeader(index == 0 ? "Only if" : "And if") { remove { rule.conditions.remove(at: index) } }
                    }
                }
                if rule.conditions.count < 6 {
                    Section {
                        addCondition
                    } header: {
                        if rule.conditions.isEmpty { PartHeader("Only if") }
                    } footer: {
                        if rule.conditions.isEmpty { Text("Optional. Without a condition it runs every time.") }
                    }
                }
                ForEach(rule.actions.indices, id: \.self) { index in
                    Section {
                        step(index)
                    } header: {
                        PartHeader(index == 0 ? "Then" : "And then", remove: rule.actions.count > 1 ? { remove { rule.actions.remove(at: index) } } : nil)
                    }
                }
                Section {
                    if rule.actions.count < 12 { addStep }
                } footer: {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        if let status { Text(status) }
                        Text("Unlocking and opening are left to people.")
                        if let error { Text(error).foregroundStyle(.red) }
                    }
                }
                if !rule.isNew {
                    Section {
                        Button("Delete Automation", role: .destructive) { deleting = true }
                            .frame(maxWidth: .infinity)
                            .confirmationDialog("Delete \(rule.name)?", isPresented: $deleting, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) { Task { await remove() } }
                            }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .animation(.smooth, value: rule)
            .navigationTitle(rule.isNew ? "New Automation" : "Edit Automation")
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

    private func remove(_ change: () -> Void) {
        Haptics.tick()
        withAnimation(.smooth) { change() }
    }

    /// Where the sun times come from, and today's, for a rule that starts on one.
    private var sunWords: String {
        guard let location else { return "Set your home's location in Hearth on the web so it knows when the sun rises and sets." }
        guard let sun, let rise = ISO8601.parse(sun.sunrise), let set = ISO8601.parse(sun.sunset) else { return location.name }
        return "\(location.name): sunrise \(rise.formatted(date: .omitted, time: .shortened)), sunset \(set.formatted(date: .omitted, time: .shortened))."
    }

    private var status: String? {
        if rule.enabled, let snoozed = rule.snoozedUntil.flatMap(ISO8601.parse), snoozed > Date() {
            return "Snoozed until \(snoozed.formatted(.dateTime.weekday(.abbreviated).hour().minute()))."
        }
        return rule.lastRun.flatMap(ISO8601.parse).map { "Last ran \($0.formatted(.dateTime.weekday(.abbreviated).hour().minute()))." }
    }

    // MARK: When

    @ViewBuilder private var trigger: some View {
        Picker("Starts", selection: Binding(get: { rule.trigger.type }, set: pickTrigger)) {
            Label("At a time", systemImage: "clock").tag("time")
            Label("At sunrise or sunset", systemImage: "sunset").tag("sun")
            if !watchable.isEmpty { Label("When a device changes", systemImage: "sensor").tag("device") }
        }
        .accessibilityIdentifier("automationTrigger")
        let days = Binding(get: { rule.trigger.days ?? [] }, set: { rule.trigger.days = $0 })
        switch rule.trigger.type {
        case "time":
            DatePicker("Time", selection: RuleClock.binding($rule.trigger.at, default: "07:00"), displayedComponents: .hourAndMinute)
            DaysRow(days: days)
        case "sun":
            let event = rule.trigger.event ?? "sunset"
            Picker("Sun", selection: Binding(get: { event }, set: { rule.trigger.event = $0 })) {
                Text("Sunrise").tag("sunrise")
                Text("Sunset").tag("sunset")
            }
            let offset = rule.trigger.offset ?? 0
            Picker("Timing", selection: Binding(get: { offset }, set: { rule.trigger.offset = $0 })) {
                ForEach(Array(Set([-60, -30, -15, 0, 15, 30, 60, offset])).sorted(), id: \.self) { Text(Self.offsetWords($0, event)).tag($0) }
            }
            DaysRow(days: days)
        default:
            let device = devices.first { $0.id == rule.trigger.deviceId }
            DevicePicker(devices: watchable, selection: rule.trigger.deviceId) { id in
                rule.trigger.deviceId = id
                rule.trigger.match = devices.first { $0.id == id }.flatMap { AutomationOptions.matches($0).first?.match }
            }
            MatchRows(title: "Changes", device: device, match: Binding(get: { rule.trigger.match ?? .init(is: "offline") }, set: { rule.trigger.match = $0 }))
            if !AutomationOptions.presses.contains(rule.trigger.match?.is ?? "") {
                let held = rule.trigger.forMinutes ?? 0
                Picker("For", selection: Binding(get: { held }, set: { rule.trigger.forMinutes = $0 })) {
                    ForEach(Array(Set([0, 1, 5, 10, 15, 30, 60, held])).sorted(), id: \.self) { Text($0 == 0 ? "Right away" : "\($0) min").tag($0) }
                }
            }
        }
    }

    private static func offsetWords(_ offset: Int, _ event: String) -> String {
        guard offset != 0 else { return "At \(event)" }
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

    private func conditionBinding(_ index: Int) -> Binding<Automation.Condition> {
        Binding {
            rule.conditions.indices.contains(index) ? rule.conditions[index] : Automation.Condition(type: "sun", when: "night")
        } set: {
            if rule.conditions.indices.contains(index) { rule.conditions[index] = $0 }
        }
    }

    @ViewBuilder private func condition(_ index: Int) -> some View {
        let condition = conditionBinding(index)
        switch condition.wrappedValue.type {
        case "sun":
            Picker("When", selection: Binding(get: { condition.wrappedValue.when ?? "night" }, set: { condition.wrappedValue.when = $0 })) {
                Text("After dark").tag("night")
                Text("In daylight").tag("day")
            }
        case "time":
            DatePicker("From", selection: RuleClock.binding(condition.after, default: "22:00"), displayedComponents: .hourAndMinute)
            DatePicker("Until", selection: RuleClock.binding(condition.before, default: "06:00"), displayedComponents: .hourAndMinute)
        default:
            let device = devices.first { $0.id == condition.wrappedValue.deviceId }
            DevicePicker(devices: watchable, selection: condition.wrappedValue.deviceId) { id in
                condition.wrappedValue.deviceId = id
                condition.wrappedValue.match = devices.first { $0.id == id }.flatMap { AutomationOptions.matches($0).first { !AutomationOptions.presses.contains($0.key) }?.match }
            }
            MatchRows(title: "Is", device: device, match: Binding(get: { condition.wrappedValue.match ?? .init(is: "offline") }, set: { condition.wrappedValue.match = $0 }), conditional: true)
        }
    }

    private var addCondition: some View {
        AddMenu(title: "Add Condition") {
            Button("After dark", systemImage: "moon") { rule.conditions.append(Automation.Condition(type: "sun", when: "night")) }
            Button("Between two times", systemImage: "clock") { rule.conditions.append(Automation.Condition(type: "time", after: "22:00", before: "06:00")) }
            if let device = watchable.first, let match = AutomationOptions.matches(device).first(where: { !AutomationOptions.presses.contains($0.key) }) {
                Button("A device is in a state", systemImage: "sensor") { rule.conditions.append(Automation.Condition(type: "device", deviceId: device.id, match: match.match)) }
            }
        }
        .accessibilityIdentifier("addCondition")
    }

    // MARK: Then

    private func actionBinding(_ index: Int) -> Binding<Automation.Action> {
        Binding {
            rule.actions.indices.contains(index) ? rule.actions[index] : Automation.Action(type: "notify")
        } set: {
            if rule.actions.indices.contains(index) { rule.actions[index] = $0 }
        }
    }

    @ViewBuilder private func step(_ index: Int) -> some View {
        let action = actionBinding(index)
        switch action.wrappedValue.type {
        case "scene":
            Picker("Run Scene", selection: Binding(get: { action.wrappedValue.sceneId ?? "" }, set: { action.wrappedValue.sceneId = $0 })) {
                ForEach(scenes) { Text($0.name).tag($0.id) }
            }
        case "notify":
            LabeledContent("Alert") {
                TextField("Title", text: Binding(get: { action.wrappedValue.title ?? "" }, set: { action.wrappedValue.title = String($0.prefix(80)) }))
                    .multilineTextAlignment(.trailing)
            }
            TextField("Details (optional)", text: Binding(get: { action.wrappedValue.body ?? "" }, set: { action.wrappedValue.body = String($0.prefix(200)) }), axis: .vertical)
        default:
            let device = devices.first { $0.id == action.wrappedValue.deviceId }
            let options = device.map(AutomationOptions.commands) ?? []
            let key = AutomationOptions.key(options, action.wrappedValue.command)
            let option = options.first { $0.key == key }
            DevicePicker(devices: controllable, selection: action.wrappedValue.deviceId) { id in
                action.wrappedValue.deviceId = id
                action.wrappedValue.command = devices.first { $0.id == id }.flatMap { AutomationOptions.commands($0).first?.command }
            }
            Picker("Action", selection: Binding(get: { key ?? "" }, set: { next in action.wrappedValue.command = options.first { $0.key == next }?.command })) {
                ForEach(options, id: \.key) { Text($0.label).tag($0.key) }
            }
            if let range = option?.value, let command = action.wrappedValue.command {
                let value = command.amount ?? range.min
                VStack(alignment: .leading, spacing: Space.xs) {
                    LabeledContent(option?.label.replacingOccurrences(of: "Set ", with: "").capitalizedFirst ?? "Value", value: "\(AutomationOptions.number(value))\(range.unit)")
                    Slider(value: Binding(get: { value }, set: { action.wrappedValue.command = command.with(amount: min(range.max, max(range.min, ($0 / range.step).rounded() * range.step))) }), in: range.min...range.max)
                }
                .padding(.vertical, Space.xxs)
            }
        }
    }

    private var addStep: some View {
        AddMenu(title: "Add Step") {
            if let device = controllable.first, let option = AutomationOptions.commands(device).first {
                Button("Control a device", systemImage: "lightswitch.on") { rule.actions.append(Automation.Action(type: "device", deviceId: device.id, command: option.command)) }
            }
            if let scene = scenes.first {
                Button("Run a scene", systemImage: "theatermasks") { rule.actions.append(Automation.Action(type: "scene", sceneId: scene.id)) }
            }
            Button("Send an alert", systemImage: "bell") { rule.actions.append(Automation.Action(type: "notify", title: rule.name, body: "")) }
        }
        .accessibilityIdentifier("addStep")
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

/// A part's title over its rows, with Remove for a part that can go.
private struct PartHeader: View {
    let title: String
    let remove: (() -> Void)?

    init(_ title: String, remove: (() -> Void)? = nil) {
        self.title = title
        self.remove = remove
    }

    var body: some View {
        HStack {
            Text(title).font(.headline).foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
            Spacer()
            if let remove { Button("Remove", action: remove).font(.subheadline) }
        }
        .textCase(nil)
    }
}

/// A row that opens a menu of what can be added.
private struct AddMenu<Items: View>: View {
    let title: String
    @ViewBuilder var items: Items

    var body: some View {
        Menu { items } label: { Label(title, systemImage: "plus.circle.fill").frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
            .menuOrder(.fixed)
    }
}

/// The days a rule runs, chosen on a page of their own as the Clock app's Repeat is; none chosen means every day.
private struct DaysRow: View {
    @Binding var days: [Int]

    var body: some View {
        NavigationLink {
            Form {
                Section {
                    preset("Every Day", [])
                    preset("Weekdays", [1, 2, 3, 4, 5])
                    preset("Weekends", [0, 6])
                }
                Section {
                    ForEach(0..<7, id: \.self) { day in
                        check(Calendar.current.weekdaySymbols[day], days.contains(day)) { days = days.contains(day) ? days.filter { $0 != day } : (days + [day]).sorted() }
                    }
                }
            }
            .navigationTitle("Repeat")
            .navigationBarTitleDisplayMode(.inline)
        } label: {
            LabeledContent("Repeat", value: AutomationOptions.dayWords(days).capitalizedFirst)
        }
        .accessibilityIdentifier("automationDays")
    }

    private func preset(_ title: String, _ set: [Int]) -> some View {
        check(title, days.sorted() == set || (set.isEmpty && days.count == 7)) { days = set }
    }

    private func check(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.tick(); action() } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if on { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint) }
            }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A device, picked from a menu grouped by room.
private struct DevicePicker: View {
    let devices: [Device]
    let selection: String?
    let pick: (String) -> Void

    var body: some View {
        let rooms = Dictionary(grouping: devices) { $0.room ?? "Other" }.sorted { $0.key < $1.key }
        Picker("Device", selection: Binding(get: { selection ?? "" }, set: { Haptics.tick(); pick($0) })) {
            if selection.map({ id in !devices.contains { $0.id == id } }) ?? true { Text("Choose").tag("") }
            ForEach(rooms, id: \.key) { room, members in
                Section(room) {
                    ForEach(members) { Text($0.name).tag($0.id) }
                }
            }
        }
    }
}

/// What a device does or is, and the number when the state is above or below one.
private struct MatchRows: View {
    let title: String
    let device: Device?
    @Binding var match: Automation.Match
    var conditional = false

    var body: some View {
        let options = device.map(AutomationOptions.matches)?.filter { !conditional || !AutomationOptions.presses.contains($0.key) } ?? []
        Picker(title, selection: Binding(get: { match.is }, set: { key in if let option = options.first(where: { $0.key == key }) { match = option.match } })) {
            ForEach(options, id: \.key) { Text(words($0.label).capitalizedFirst).tag($0.key) }
        }
        if let value = match.value {
            LabeledContent("Value") {
                TextField("Value", value: Binding(get: { value }, set: { match.value = $0 }), format: .number)
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private func words(_ label: String) -> String {
        guard conditional else { return label }
        return ["opens": "open", "closes": "closed", "locks": "locked", "unlocks": "unlocked"][label] ?? label.replacingOccurrences(of: "turns ", with: "")
    }
}

/// `HH:mm` text as a `Date` for a time picker.
enum RuleClock {
    static func binding(_ text: Binding<String?>, default fallback: String) -> Binding<Date> {
        Binding {
            let parts = (text.wrappedValue ?? fallback).split(separator: ":").compactMap { Int($0) }
            return Calendar.current.date(bySettingHour: parts.first ?? 7, minute: parts.dropFirst().first ?? 0, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            text.wrappedValue = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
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
