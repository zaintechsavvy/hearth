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
    @State private var path: [Int] = []
    @FocusState private var naming: Bool

    private var devices: [Device] { (store.snapshot?.devices ?? []).filter { !$0.isHomeKit }.sorted { ($0.room ?? "~", $0.name) < ($1.room ?? "~", $1.name) } }
    private var watchable: [Device] { devices.filter { !["camera", "scene"].contains($0.kind) && !AutomationOptions.matches($0).isEmpty } }
    private var controllable: [Device] { devices.filter { !AutomationOptions.commands($0).isEmpty } }
    private var scenes: [HearthScene] { store.snapshot?.scenes ?? [] }

    var body: some View {
        NavigationStack(path: $path) {
            GlassForm {
                Section {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        TextField("Name", text: $rule.name)
                            .font(.title3.weight(.medium))
                            .textInputAutocapitalization(.sentences)
                            .submitLabel(.done)
                            .focused($naming)
                            .accessibilityIdentifier("automationName")
                        Text(AutomationOptions.summary(rule, devices: devices, scenes: scenes))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                            .accessibilityIdentifier("automationSummary")
                    }
                    .padding(.vertical, Space.xxs)
                }
                Section {
                    trigger
                } header: {
                    PartHeader("When")
                } footer: {
                    if rule.trigger.type == "sun" { GlassFooter(sunWords) }
                }
                if rule.conditions.isEmpty {
                    Section {
                        addCondition
                    } header: {
                        PartHeader("If", note: "Optional")
                    }
                } else {
                    ForEach(rule.conditions.indices, id: \.self) { index in
                        Section {
                            condition(index)
                            if index == rule.conditions.count - 1, rule.conditions.count < 6 { addCondition }
                        } header: {
                            PartHeader(index == 0 ? "If" : "And If") { remove { rule.conditions.remove(at: index) } }
                        }
                    }
                }
                Section {
                    ForEach(rule.actions.indices, id: \.self) { index in
                        NavigationLink(value: index) { StepRow(action: rule.actions[index], devices: devices, scenes: scenes) }
                            
                    }
                    .onDelete(perform: rule.actions.count > 1 ? { offsets in remove { rule.actions.remove(atOffsets: offsets) } } : nil)
                    if rule.actions.count < 12 { addStep }
                } header: {
                    PartHeader("Then")
                } footer: {
                    GlassFooter([status, "Automations never unlock or open anything."].compactMap(\.self).joined(separator: " "))
                }
                if let error { Section { Label(error, systemImage: "exclamationmark.circle") } }
                if !rule.isNew {
                    Section {
                        DestructiveButton(title: "Delete Automation", question: "Delete \(rule.name)?", confirm: "Delete") { await remove() }
                    }
                }
            }
            .labelStyle(OutlineLabel())
            .listSectionSpacing(Space.l)
            .contentMargins(.top, Space.xxs, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .animation(.smooth, value: rule)
            .navigationDestination(for: Int.self) { index in
                GlassForm {
                    step(index)
                    if rule.actions.count > 1 {
                        Section {
                            DestructiveButton(title: "Remove Step", question: "Remove this step?", confirm: "Remove") {
                                path.removeAll()
                                remove { if rule.actions.indices.contains(index) { rule.actions.remove(at: index) } }
                            }
                        }
                    }
                }
                .labelStyle(OutlineLabel())
                .animation(.smooth, value: rule)
                .glassTitle(StepRow.title(rule.actions.indices.contains(index) ? rule.actions[index].type : ""))
            }
            .glassTitle(rule.isNew ? "New Automation" : "Edit Automation")
            .onChange(of: path) { naming = false }
            .environment(\.automationBlur) { naming = false }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { Task { await save() } } label: { Text(rule.isNew ? "Create" : "Save") }
                        .disabled(saving || incomplete)
                        .accessibilityIdentifier("saveAutomation")
                }
            }
        }
        .presentationSizing(.form)
    }

    private var incomplete: Bool {
        rule.name.trimmingCharacters(in: .whitespaces).isEmpty || rule.actions.contains {
            ($0.type == "device" && $0.command == nil) || ($0.type == "notify" && ($0.title ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
        }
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
            Text("Time").tag("time")
            Text("Sunrise or Sunset").tag("sun")
            if !watchable.isEmpty { Text("Device").tag("device") }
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
            Picker("Time of Day", selection: Binding(get: { condition.wrappedValue.when ?? "night" }, set: { condition.wrappedValue.when = $0 })) {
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
                Button("A device’s state", systemImage: "sensor") { rule.conditions.append(Automation.Condition(type: "device", deviceId: device.id, match: match.match)) }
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
            Picker("Scene", selection: Binding(get: { action.wrappedValue.sceneId ?? "" }, set: { Haptics.tick(); action.wrappedValue.sceneId = $0 })) {
                ForEach(scenes) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        case "notify":
            Section {
                TextField("Title", text: Binding(get: { action.wrappedValue.title ?? "" }, set: { action.wrappedValue.title = String($0.prefix(80)) }))
                TextField("Message (optional)", text: Binding(get: { action.wrappedValue.body ?? "" }, set: { action.wrappedValue.body = String($0.prefix(200)) }), axis: .vertical)
            } footer: {
                GlassFooter("Sent as a notification to this home’s phones.")
            }
        case "wait":
            let seconds = action.wrappedValue.seconds ?? 60
            Section {
                Picker("Wait", selection: Binding(get: { seconds }, set: { Haptics.tick(); action.wrappedValue.seconds = $0 })) {
                    ForEach(Array(Set([10, 30, 60, 300, 600, 900, 1800, 3600, seconds])).sorted(), id: \.self) { Text(AutomationOptions.waitWords($0)).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } footer: {
                GlassFooter("The next step runs once the wait is over.")
            }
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
            if !controllable.isEmpty {
                Button(StepRow.title("device"), systemImage: StepRow.symbol("device")) { addStep(Automation.Action(type: "device")) }
            }
            if let scene = scenes.first {
                Button(StepRow.title("scene"), systemImage: StepRow.symbol("scene")) { addStep(Automation.Action(type: "scene", sceneId: scene.id)) }
            }
            Button(StepRow.title("notify"), systemImage: StepRow.symbol("notify")) { addStep(Automation.Action(type: "notify", title: rule.name, body: "")) }
            Button(StepRow.title("wait"), systemImage: StepRow.symbol("wait")) { addStep(Automation.Action(type: "wait", seconds: 60)) }
        }
        .accessibilityIdentifier("addStep")
    }

    private func addStep(_ action: Automation.Action) {
        rule.actions.append(action)
        path = [rule.actions.count - 1]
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

/// One step in the list under Then, as a sentence with its kind's symbol.
private struct StepRow: View {
    let action: Automation.Action
    let devices: [Device]
    let scenes: [HearthScene]

    static func title(_ type: String) -> String {
        ["device": "Control a Device", "scene": "Run a Scene", "notify": "Send an Alert", "wait": "Wait"][type] ?? "Step"
    }

    static func symbol(_ type: String) -> String {
        ["device": "lightswitch.on", "scene": "theatermasks", "notify": "bell", "wait": "timer"][type] ?? "circle"
    }

    var body: some View {
        let words = self.words
        Label {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(words.title).foregroundStyle(words.ready ? .primary : .secondary)
                if let detail = words.detail { Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
            }
        } icon: {
            Image(systemName: Self.symbol(action.type))
        }
    }

    private var words: (title: String, detail: String?, ready: Bool) {
        switch action.type {
        case "scene": return ("Run \(scenes.first { $0.id == action.sceneId }?.name ?? "a scene")", nil, true)
        case "notify":
            let title = action.title ?? ""
            return (title.isEmpty ? "Send an alert" : "Send \u{201C}\(title)\u{201D}", action.body.flatMap { $0.isEmpty ? nil : $0 }, !title.isEmpty)
        case "wait": return ("Wait \(AutomationOptions.waitWords(action.seconds ?? 60))", nil, true)
        default:
            guard let device = devices.first(where: { $0.id == action.deviceId }), let command = action.command else { return ("Choose a device", nil, false) }
            return (AutomationOptions.actionWords(device, command).capitalizedFirst, device.room, true)
        }
    }
}

/// A part's title over its rows, with a quiet note or Remove beside it.
private struct PartHeader: View {
    let title: String
    var note: String?
    let remove: (() -> Void)?

    init(_ title: String, note: String? = nil, remove: (() -> Void)? = nil) {
        self.title = title
        self.note = note
        self.remove = remove
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            GlassHeader(title)
            if let note { Text(note).font(.subheadline).foregroundStyle(.secondary).textCase(nil) }
            Spacer()
            if let remove { Button("Remove", action: remove).font(.subheadline).textCase(nil) }
        }
        .foregroundStyle(.primary)
    }
}

/// A row that opens a menu of what can be added.
private struct AddMenu<Items: View>: View {
    let title: String
    @ViewBuilder var items: Items

    var body: some View {
        Menu { items } label: { Label(title, systemImage: "plus").frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
            .menuOrder(.fixed)
    }
}

/// The days a rule runs, chosen on a page of their own as the Clock app's Repeat is; none chosen means every day.
private struct DaysRow: View {
    @Binding var days: [Int]
    @Environment(\.automationBlur) private var blur

    var body: some View {
        NavigationLink {
            GlassForm {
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
            .glassTitle("Repeat")
            .onAppear(perform: blur)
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

/// A device row that opens the device list.
private struct DevicePicker: View {
    let devices: [Device]
    let selection: String?
    let pick: (String) -> Void
    @Environment(\.automationBlur) private var blur

    var body: some View {
        NavigationLink {
            DevicePickerList(devices: devices, selection: selection, identifying: true) { if let id = $0 { pick(id) } }.onAppear(perform: blur)
        } label: {
            LabeledContent("Device", value: devices.first { $0.id == selection }?.name ?? "Choose")
        }
        .accessibilityIdentifier("automationDevice")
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

private extension EnvironmentValues {
    /// Ends editing the rule's name, so the keyboard does not come back over the editor when a pushed page closes.
    @Entry var automationBlur: () -> Void = {}
}
